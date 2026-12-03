defmodule StrawberryWeb.BrowserKeysTest do
  use StrawberryWeb.ConnCase
  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Accounts.KeyEvent
  @path "/admin/api/keys"

  test "session owners issue scoped keys, see a prefix afterwards and revoke with an audit trail",
       %{conn: conn} do
    password = "local-device-test-password"
    {:ok, owner} = Accounts.bootstrap_user(:regular, "keys-owner", password)
    {:ok, admin} = Accounts.bootstrap_user(:superuser, "keys-admin", password)

    login = fn user ->
      init_test_session(conn, %{session_token: Accounts.create_session(user)})
    end

    regular = login.(owner)
    elevated = login.(admin)
    assert response(get(conn, @path), 401) == ""

    assert %{"apps" => [%{"id" => "metrics"}, %{"id" => "mailbox"}], "keys" => []} =
             json_response(get(regular, @path), 200)

    admin_apps = json_response(get(elevated, @path), 200)["apps"]
    assert Enum.any?(admin_apps, &(&1["id"] == "minecraft"))

    attrs = %{"label" => "Desk", "scopes" => ["mailbox:read"], "lifetime" => "30"}
    assert response(post(regular, @path, %{attrs | "scopes" => ["music:read"]}), 403)

    assert_error_sent 403, fn ->
      regular |> put_private(:plug_skip_csrf_protection, false) |> post(@path, attrs)
    end

    response = post(regular, @path, attrs)
    assert get_resp_header(response, "cache-control") == ["no-store"]
    assert %{"key" => %{"id" => id}, "secret" => secret} = json_response(response, 201)
    assert {:ok, _} = Accounts.authenticate_key(secret)
    list = get(regular, @path)

    assert %{"keys" => [%{"id" => ^id, "scopes" => ["mailbox:read"]} = item]} =
             json_response(list, 200)

    refute Map.has_key?(item, "digest")
    refute String.contains?(list.resp_body, secret)
    assert json_response(get(elevated, @path), 200)["keys"] == []
    assert response(delete(elevated, @path <> "/" <> id), 404)
    assert response(delete(regular, @path <> "/" <> id), 204) == ""
    assert response(delete(regular, @path <> "/" <> id), 204) == ""
    assert Accounts.authenticate_key(secret) == :error

    assert Enum.sort(
             Enum.map(Repo.all_by(KeyEvent, api_key_id: id, actor_id: owner.id), & &1.action)
           ) == [:created, :revoked]

    assert json_response(post(elevated, @path, %{attrs | "scopes" => ["music:read"]}), 201)
  end
end
