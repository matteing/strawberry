defmodule StrawberryWeb.BackofficeSessionTest do
  use StrawberryWeb.ConnCase
  import Phoenix.LiveViewTest
  require Phoenix.ChannelTest

  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Accounts.Session

  setup %{conn: conn} do
    password = "local-test-password"
    {:ok, user} = Accounts.bootstrap_user(:regular, "session-user", password)
    login = post(conn, "/admin/login", %{username: user.username, password: password})
    %{login: login, token: get_session(login, :session_token), user: user}
  end

  test "logging out invalidates every live tab in the session", %{login: login} do
    {:ok, first, _} = live(recycle(login), "/admin/apps/mailbox")
    {:ok, second, _} = live(recycle(login), "/admin/apps/mailbox")

    assert redirected_to(post(recycle(login), "/admin/logout")) == "/admin/login"
    assert_redirect(first, "/admin/login")
    assert_redirect(second, "/admin/login")
  end

  test "an idle live tab loses access at the session deadline", %{login: login, token: token} do
    expires_at = DateTime.utc_now(:second) |> DateTime.add(2)

    Session
    |> Repo.get_by!(digest: :crypto.hash(:sha256, token))
    |> Ecto.Changeset.change(expires_at: expires_at)
    |> Repo.update!()

    {:ok, view, _} = live(recycle(login), "/admin/apps/mailbox")
    assert_redirect(view, "/admin/login", 2_500)
    assert Accounts.session_user(token) == nil
  end

  test "disabling an account invalidates its sessions and key transports", ctx do
    {:ok, view, _} = live(recycle(ctx.login), "/admin/apps/mailbox")
    {:ok, {key, token}} = Accounts.create_key(ctx.user, "mailbox", "read_write", "Desk", "never")
    info = %{auth_token: token, peer_data: %{address: {10, 0, 0, 88}}}
    device = StrawberryWeb.DeviceSocket
    assert {:ok, socket} = Phoenix.ChannelTest.connect(device, %{}, connect_info: info)
    assert {:ok, transport} = device.init({%{}, socket})
    topic = Accounts.socket_id(key.id)

    assert :ok = Accounts.disable_user(ctx.user)
    assert_redirect(view, "/admin/login")
    assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect"} = message
    assert {:stop, {:shutdown, :disconnected}, _} = device.handle_info(message, transport)

    assert Accounts.session_user(ctx.token) == nil
    assert Accounts.authenticate_key(token) == :error
  end
end
