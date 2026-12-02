defmodule StrawberryWeb.MusicPolicyTest do
  use StrawberryWeb.ConnCase
  import Phoenix.ChannelTest

  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Music.{Artwork, Policy}
  alias StrawberryWeb.{DeviceSocket, MusicSocket}

  @endpoints [
    {:get, "/v1/music/snapshot", :public},
    {:get, "/v1/music/current", :public},
    {:get, "/v1/music/recent", :public},
    {:get, "/v1/music/artwork?albumId=1", :public},
    {:post, "/v1/music/socket-token", :public},
    {:get, "/v1/music/history", :history},
    {:get, "/v1/apps/music/access", :public},
    {:post, "/v1/apps/music/access", :write}
  ]

  for {role, app, preset, grants} <- [
        {:superuser, "music", "read_write", [:public, :history, :write]},
        {:superuser, "music", "website", [:public]},
        {:superuser, "music", "write_only", [:write]},
        {:superuser, "mailbox", "read_write", []},
        {:regular, "mailbox", "read_write", []}
      ] do
    test "#{role} with #{app}/#{preset} reaches only the permitted Music endpoints and topics" do
      user = create_user(unquote(role))
      {_, token} = create_key(user, unquote(app), unquote(preset))
      grants = unquote(grants)

      if :public in grants do
        Req.Test.expect(Artwork, fn conn ->
          header = %{id: "album-detail-header - 1"}
          data = Jason.encode!(%{data: [%{data: %{sections: [%{items: [header]}]}}]})
          body = ~s(<script type="application/json" id="serialized-server-data">#{data}</script>)
          send_resp(conn, 200, body)
        end)
      end

      for {method, path, grant} <- @endpoints do
        conn = dispatch(bearer(token), @endpoint, method, path)

        if grant in grants do
          assert conn.status == 200, "#{method} #{path} returned #{conn.status}"

          if path == "/v1/music/socket-token" do
            assert %{"token" => ticket, "topic" => "music:public"} = json_response(conn, 200)
            assert {:ok, socket} = connect_socket(MusicSocket, ticket)
            assert {:ok, _, _} = subscribe_and_join(socket, "music:public")
          end
        else
          assert conn.status == 403, "#{method} #{path} returned #{conn.status}"
          assert %{"code" => "forbidden"} = json_response(conn, 403)
        end
      end

      Req.Test.verify!(Artwork)
      assert {:ok, device} = connect_socket(DeviceSocket, token)

      for topic <- ["music:public", "app:music"] do
        if :public in grants do
          assert {:ok, _, _} = subscribe_and_join(device, topic)
        else
          assert {:error, %{reason: "forbidden"}} = subscribe_and_join(device, topic)
        end
      end
    end
  end

  test "every Music endpoint requires a credential", %{conn: conn} do
    for {method, path, _grant} <- @endpoints do
      assert %{"code" => "invalid_token"} =
               conn |> dispatch(@endpoint, method, path) |> json_response(401)
    end
  end

  test "a ticket and a channel join recheck the parent's effective scopes" do
    user = create_user(:superuser)
    {key, token} = create_key(user, "music", "website")

    assert %{"token" => ticket} =
             bearer(token) |> post("/v1/music/socket-token") |> json_response(200)

    assert {:ok, socket} = connect_socket(MusicSocket, ticket)
    Repo.update!(Ecto.Changeset.change(user, role: :regular))
    key_id = key.id
    assert {:ok, %{key_id: ^key_id, scopes: []}} = Accounts.authenticate_key(token)

    assert :error = connect_socket(MusicSocket, ticket)
    assert {:error, %{reason: "forbidden"}} = subscribe_and_join(socket, "music:public")

    for {method, path, _grant} <- @endpoints do
      assert %{"code" => "forbidden"} =
               bearer(token) |> dispatch(@endpoint, method, path) |> json_response(403)
    end
  end

  test "the policy denies unknown operations and missing scopes" do
    actor = %{scopes: ~w(music:read music:write music:public:read)}

    refute Policy.allowed?({:rest, :unknown}, actor)
    refute Policy.allowed?({:rest, :subscribe}, actor)
    refute Policy.allowed?(:unknown, actor)
    refute Policy.allowed?({:rest, :current}, nil)
    refute Policy.allowed?({:rest, :current}, %{scopes: "music:read"})
  end

  defp create_user(role) do
    {:ok, user} = Accounts.bootstrap_user(role, "music-policy-user", "local-test-password")
    user
  end

  defp create_key(user, app, preset) do
    {:ok, key_and_token} = Accounts.create_key(user, app, preset, "Test", "90")
    key_and_token
  end

  defp bearer(token), do: build_conn() |> put_req_header("authorization", "Bearer " <> token)

  defp connect_socket(module, token) do
    Phoenix.ChannelTest.connect(module, %{},
      connect_info: %{auth_token: token, peer_data: %{address: {10, 0, 0, 83}}}
    )
  end
end
