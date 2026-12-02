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

  test "login, key issuance, ownership, audit, and logout", %{
    conn: conn,
    user: user,
    admin: admin
  } do
    assert redirected_to(get(conn, "/admin")) == "/admin/login"
    assert html_response(get(conn, "/admin/login"), 200) =~ "Sign in"

    login = post(conn, "/admin/login", %{username: "READER", password: @password})
    assert redirected_to(login) == "/admin"
    session_token = get_session(login, :session_token)

    created =
      login
      |> recycle()
      |> post("/admin/keys", %{grant: "mailbox/read_write", label: "Desk", lifetime: "90"})

    html = html_response(created, 201)
    [token] = Regex.run(~r/stb_[a-zA-Z0-9_-]{12}\.[a-zA-Z0-9_-]{43}/, html)
    assert get_resp_header(created, "cache-control") == ["no-store"]
    assert {:ok, %{key_id: id}} = Accounts.authenticate_key(token)
    refute html_response(get(recycle(login), "/admin"), 200) =~ token
    assert html_response(get(recycle(login), "/admin/apps/mailbox"), 200) =~ "API access"

    forbidden =
      post(recycle(login), "/admin/keys", %{grant: "music/website", label: "Site", lifetime: "90"})

    assert html_response(forbidden, 403)

    {:ok, {other_key, _}} = Accounts.create_key(admin, "mailbox", "read_write", "Other", "never")

    assert response(post(recycle(login), "/admin/keys/#{other_key.id}/revoke"), 404) =~
             "Key not found"

    assert redirected_to(post(recycle(login), "/admin/keys/#{id}/revoke")) == "/admin"
    assert json_response(get(bearer(conn, token), "/v1/apps/mailbox/access"), 401)

    assert Repo.get_by!(KeyEvent, api_key_id: id, action: :created).actor_id == user.id
    assert Repo.get_by!(KeyEvent, api_key_id: id, action: :revoked).actor_id == user.id

    assert redirected_to(post(recycle(login), "/admin/logout")) == "/admin/login"
    assert Accounts.session_user(session_token) == nil
  end

  test "one key spans apps and loses only the grants removed by a role change", %{
    conn: conn,
    admin: admin
  } do
    session = Accounts.create_session(admin)
    owner = Plug.Test.init_test_session(conn, %{session_token: session})

    created =
      post(owner, "/admin/keys", %{
        scopes: ~w(music:public:read mailbox:write mailbox:write),
        label: "Device",
        lifetime: "90"
      })

    [token] = Regex.run(~r/stb_[a-zA-Z0-9_-]{12}\.[a-zA-Z0-9_-]{43}/, html_response(created, 201))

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
      assert html_response(
               post(conn, "/admin/login", %{username: "unknown", password: @password}),
               401
             )
    end

    response = post(conn, "/admin/login", %{username: "unknown", password: @password})
    assert html_response(response, 429)
    assert [seconds] = get_resp_header(response, "retry-after")
    assert String.to_integer(seconds) > 0
  end

  defp bearer(conn, token), do: put_req_header(conn, "authorization", "Bearer " <> token)
end
