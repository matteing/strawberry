defmodule StrawberryWeb.PlatformTest do
  use StrawberryWeb.ConnCase

  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Accounts.KeyEvent

  @password "local-test-password"

  setup do
    {:ok, user} = Accounts.bootstrap_user(:regular, "reader", @password)
    {:ok, admin} = Accounts.bootstrap_user(:superuser, "owner", @password)
    %{user: user, admin: admin}
  end

  test "the bearer gate runs for every v1 path, before parsing request bodies", %{conn: conn} do
    for {method, path} <- [
          {:get, "/v1"},
          {:get, "/v1/apps/mailbox/access"},
          {:post, "/v1/apps/mailbox/access"},
          {:delete, "/v1/unknown"},
          {:get, "/%761/music/current"},
          {:post, "/v%31/apps/mailbox/access"},
          {:post, "http://www.example.com//%76%31//music/socket-token"}
        ] do
      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> dispatch(@endpoint, method, path, "{broken")

      assert %{"code" => "invalid_token", "request_id" => id} = json_response(response, 401)
      assert is_binary(id)
      assert get_resp_header(response, "www-authenticate") == ["Bearer"]
    end
  end

  test "the v1 router rejects requests without an actor even without the endpoint gate" do
    response =
      :get
      |> Plug.Test.conn("/%761/music/current")
      |> StrawberryWeb.Router.call(StrawberryWeb.Router.init([]))

    assert json_response(response, 401)["code"] == "invalid_token"
  end

  test "write-only and website scopes enforce access", %{conn: conn, user: user, admin: admin} do
    {:ok, {_, write_only}} = Accounts.create_key(user, "mailbox", "write_only", "Button", "never")
    {:ok, {_, website}} = Accounts.create_key(admin, "music", "website", "Site", "90")

    assert json_response(get(bearer(conn, write_only), "/v1/apps/mailbox/access"), 403)["code"] ==
             "forbidden"

    assert json_response(post(bearer(conn, write_only), "/v1/apps/mailbox/access"), 200)["access"] ==
             "write"

    assert json_response(get(bearer(conn, website), "/%761/apps/music/access"), 200)["access"] ==
             "read"

    assert json_response(post(bearer(conn, website), "/v1/apps/music/access"), 403)
    assert json_response(get(bearer(conn, website), "/v1/apps/mailbox/access"), 403)
    assert json_response(get(bearer(conn, website), "/v1/apps/missing/access"), 404)
    assert json_response(get(bearer(conn, website), "/v1/unknown"), 404)

    assert %{"operations" => ["send"]} =
             json_response(get(bearer(conn, write_only), "/v1/apps/mailbox/capabilities"), 200)

    wrong = delete(bearer(conn, website), "/%761/mailbox/messages")
    assert json_response(wrong, 405)["code"] == "method_not_allowed"
    assert get_resp_header(wrong, "allow") == ["HEAD, GET, POST"]
    assert response(head(bearer(conn, website), "/v1/music/snapshot"), 200) == ""
  end

  test "one key spans apps and loses only the grants removed by a role change", %{
    conn: conn,
    admin: admin
  } do
    session = Accounts.create_session(admin)
    owner = Plug.Test.init_test_session(conn, %{session_token: session})

    created =
      post(owner, "/admin/api/keys", %{
        scopes: ~w(music:public:read mailbox:write mailbox:write),
        label: "Device",
        lifetime: "90"
      })

    %{"secret" => token} = json_response(created, 201)

    assert {:ok, %{scopes: ~w(mailbox:write music:public:read), key_id: id}} =
             Accounts.authenticate_key(token)

    assert Repo.get_by!(KeyEvent, api_key_id: id, action: :created).actor_id == admin.id
    api = bearer(conn, token)
    assert json_response(get(api, "/v1/music/current"), 200)
    assert response(get(api, "/v1/music/history"), 403)

    assert %{"operations" => ["send"]} =
             json_response(get(api, "/v1/apps/mailbox/capabilities"), 200)

    Repo.update!(Ecto.Changeset.change(admin, role: :regular))
    assert response(get(api, "/v1/music/current"), 403)
    assert response(post(api, "/v1/apps/mailbox/access"), 200)
    assert :ok = Accounts.revoke_key(admin, id)
    assert response(post(api, "/v1/apps/mailbox/access"), 401)
  end

  test "a mixed request is rejected in full if any scope is invalid", %{user: user} do
    for scopes <- [
          [],
          "mailbox:read",
          ~w(mailbox:write music:read),
          ~w(mailbox:read unknown:read)
        ] do
      assert {:error, _} =
               Accounts.create_key(user, %{scopes: scopes, label: "Rejected", lifetime: "90"})
    end

    assert Accounts.list_keys(user) == []
    assert Repo.aggregate(KeyEvent, :count) == 0
  end

  test "Fly proxy client addresses share one REST and socket budget per client", %{conn: conn} do
    previous = Application.fetch_env(:strawberry, :fly_proxy)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:strawberry, :fly_proxy, value)
        :error -> Application.delete_env(:strawberry, :fly_proxy)
      end
    end)

    headers = put_req_header(conn, "fly-client-ip", "192.0.2.142")
    Application.put_env(:strawberry, :fly_proxy, false)
    assert StrawberryWeb.ClientIP.prepare(headers).remote_ip == conn.remote_ip
    Application.put_env(:strawberry, :fly_proxy, true)
    assert StrawberryWeb.ClientIP.prepare(headers).remote_ip == {192, 0, 2, 142}
    invalid = put_req_header(conn, "fly-client-ip", "invalid")
    assert StrawberryWeb.ClientIP.prepare(invalid).remote_ip == conn.remote_ip
    for _ <- 1..300, do: assert(:ok == Strawberry.RateLimit.check(:api_ip, {192, 0, 2, 142}))

    for path <- ["/socket/websocket", "/music-socket/websocket", "/v1/music/current"] do
      assert get(headers, path).status == 429
    end

    assert get(put_req_header(conn, "fly-client-ip", "192.0.2.143"), "/v1/music/current").status ==
             401
  end

  test "rate limits an active key separately from other keys", %{conn: conn, user: user} do
    {:ok, {_, token}} = Accounts.create_key(user, "mailbox", "read_write", "Desk", "never")
    {:ok, {_, second_token}} = Accounts.create_key(user, "mailbox", "read_write", "Other", "90")

    conn = %{conn | remote_ip: {10, 0, 0, 79}}

    for _ <- 1..120 do
      assert json_response(get(bearer(conn, token), "/v1/apps/mailbox/access"), 200)
    end

    limited = get(bearer(conn, token), "/v1/apps/mailbox/access")
    assert json_response(limited, 429)["code"] == "rate_limited"
    assert [seconds] = get_resp_header(limited, "retry-after")
    assert String.to_integer(seconds) > 0
    assert json_response(get(bearer(conn, second_token), "/v1/apps/mailbox/access"), 200)
  end

  test "login attempts are throttled", %{conn: conn} do
    conn = %{conn | remote_ip: {10, 0, 0, 77}}

    for _ <- 1..8 do
      assert response(
               post(conn, "/admin/api/session", %{username: "unknown", password: @password}),
               401
             )
    end

    response = post(conn, "/admin/api/session", %{username: "unknown", password: @password})
    assert response(response, 429)
    assert [seconds] = get_resp_header(response, "retry-after")
    assert String.to_integer(seconds) > 0
  end

  defp bearer(conn, token), do: put_req_header(conn, "authorization", "Bearer " <> token)
end
