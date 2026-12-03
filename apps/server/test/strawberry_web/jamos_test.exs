defmodule StrawberryWeb.JamOSTest do
  use StrawberryWeb.ConnCase
  alias Strawberry.{Accounts, Mailbox}
  @origin "https://my.matteing.com"
  @session "/admin/api/session"

  test "credential writes reject query parameters even alongside a body", %{conn: conn} do
    {:ok, owner} = Accounts.bootstrap_user(:superuser, "body-only", "test-only-password")
    conn = init_test_session(conn, %{session_token: Accounts.create_session(owner)})

    for {path, field} <- [
          {@session, "password"},
          {"/admin/api/music/connection/signing-key", "signing_key"},
          {"/admin/api/music/connection/complete", "music_user_token"}
        ] do
      assert response(post(conn, path <> "?" <> field <> "=test", %{field => "test"}), 400)
    end
  end

  test "only the JamOS origin receives credentialed access", %{conn: conn} do
    allowed = options(put_req_header(conn, "origin", @origin), @session)
    assert response(allowed, 204) == ""
    assert get_resp_header(allowed, "access-control-allow-origin") == [@origin]
    assert get_resp_header(allowed, "access-control-allow-credentials") == ["true"]
    denied = get(put_req_header(conn, "origin", "https://other.example"), @session)
    assert denied.status == 403
    assert get_resp_header(denied, "access-control-allow-origin") == []
    assert response(get(conn, "/admin/api/mailbox/messages"), 401) == ""
  end

  test "JamOS restores an existing session and recipient read receipts", %{conn: conn} do
    conn = %{conn | remote_ip: {192, 0, 2, 177}}

    password = "local-jamos-test-password"
    {:ok, sender} = Accounts.bootstrap_user(:superuser, "jamos-sender", password)
    {:ok, recipient} = Accounts.bootstrap_user(:regular, "jamos-recipient", password)
    {:ok, phrase} = Mailbox.save_phrase(sender, nil, "Hello from JamOS")

    {:ok, {_, message}} =
      Mailbox.send_message(sender, %{
        "recipient_id" => recipient.id,
        "phrase_id" => phrase.id,
        "client_message_id" => Ecto.UUID.generate()
      })

    existing = init_test_session(conn, %{session_token: Accounts.create_session(sender)})

    assert %{
             "user" => %{"role" => "superuser"},
             "apps" => ["metrics", "mailbox", "music", "minecraft", "muni", "keys", "tasks"]
           } =
             json_response(get(existing, @session), 200)

    guest = get(conn, @session)
    assert %{"user" => nil, "csrf" => csrf} = json_response(guest, 200)

    login =
      guest
      |> recycle()
      |> put_private(:plug_skip_csrf_protection, false)
      |> put_req_header("x-csrf-token", csrf)
      |> post(@session, %{username: recipient.username, password: password})

    assert response(login, 204) == ""
    logged_in = get(recycle(login), @session)
    assert %{"user" => %{"role" => "regular"}, "csrf" => fresh} = json_response(logged_in, 200)
    uri = "/admin/api/mailbox/messages/" <> message.id
    assert %{"read_at" => nil} = json_response(get(recycle(logged_in), uri), 200)

    assert_error_sent 403, fn ->
      logged_in
      |> recycle()
      |> put_private(:plug_skip_csrf_protection, false)
      |> put(uri <> "/read")
    end

    write = fn ->
      logged_in
      |> recycle()
      |> put_private(:plug_skip_csrf_protection, false)
      |> put_req_header("x-csrf-token", fresh)
    end

    %{"read_at" => at} = json_response(put(write.(), uri <> "/read"), 200)
    assert is_binary(at)
    assert %{"read_at" => ^at} = json_response(get(existing, uri), 200)
    assert response(delete(write.(), @session), 204) == ""
    assert response(get(recycle(logged_in), uri), 401) == ""
  end
end
