defmodule StrawberryWeb.TasksAuthTest do
  use StrawberryWeb.ConnCase
  import Phoenix.LiveViewTest

  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Accounts.Session
  alias Oban.Web.Assets

  defp session(conn, role) do
    {:ok, user} = Accounts.bootstrap_user(role, "tasks-#{role}", "local-test-password")
    token = Accounts.create_session(user)
    {init_test_session(conn, %{session_token: token}), token}
  end

  defp start_metrics do
    # Manual Oban testing omits the connectivity and metrics processes used by the dashboard.
    conf = %{Oban.config() | testing: :disabled}
    start_supervised!({Oban.Sonar, conf: conf, name: Oban.Registry.via(Oban, Oban.Sonar)})
    start_supervised!({Oban.Met, conf: conf})
  end

  defp assets do
    font = File.read!(Application.app_dir(:oban_web, "priv/static/fonts/Inter.woff2"))
    font_hash = Base.encode16(:crypto.hash(:md5, font), case: :lower)

    [
      "/admin/tasks/css-#{Assets.current_hash(:css)}",
      "/admin/tasks/js-#{Assets.current_hash(:js)}",
      "/admin/tasks/fonts/inter-#{font_hash}"
    ]
  end

  test "every dashboard route and asset requires a current superuser session", %{conn: conn} do
    {regular, _token} = session(conn, :regular)
    {owner, token} = session(conn, :superuser)
    Accounts.delete_session(token)

    for path <- ["/admin/tasks", "/admin/tasks/jobs", "/admin/tasks/jobs/1" | assets()] do
      for denied <- [conn, owner] do
        resp = get(denied, path)
        assert redirected_to(resp) == "https://my.matteing.com/tasks"
        assert get_resp_header(resp, "cache-control") == ["no-store"]
      end

      assert response(get(regular, path), 403) == "Forbidden"
    end
  end

  test "the owner receives the dashboard and its assets without shared caching", %{conn: conn} do
    start_metrics()
    {owner, _token} = session(conn, :superuser)
    assert html_response(get(owner, "/admin/tasks"), 200) =~ "Oban"

    for path <- assets() do
      resp = get(owner, path)
      assert response(resp, 200) != ""
      assert get_resp_header(resp, "cache-control") == ["no-store"]
    end
  end

  test "LiveView rechecks a session revoked between HTTP render and socket mount", %{conn: conn} do
    start_metrics()
    {owner, token} = session(conn, :superuser)
    rendered = get(owner, "/admin/tasks")
    assert html_response(rendered, 200) =~ "Oban"
    Accounts.delete_session(token)
    assert {:error, {:redirect, %{to: "https://my.matteing.com/tasks"}}} = live(rendered)
  end

  test "LiveView checks the current owner role again on connect", %{conn: conn} do
    start_metrics()
    {owner, token} = session(conn, :superuser)
    rendered = get(owner, "/admin/tasks")
    assert html_response(rendered, 200) =~ "Oban"
    Accounts.session_user(token) |> Ecto.Changeset.change(role: :regular) |> Repo.update!()
    assert {:error, {:redirect, %{to: "https://my.matteing.com/tasks"}}} = live(rendered)
  end

  test "demotion invalidates the live dashboard and its browser session", %{conn: conn} do
    start_metrics()
    {owner, token} = session(conn, :superuser)
    {:ok, view, _} = live(owner, "/admin/tasks")
    assert :ok = Accounts.change_role(Accounts.session_user(token), :regular)
    assert_redirect(view, "https://my.matteing.com/tasks")
    assert is_nil(Accounts.session_user(token))
  end

  test "the transport checks the current role before dispatching component events", %{conn: conn} do
    {_owner, token} = session(conn, :superuser)
    info = %{session: %{"session_token" => token}}
    {:ok, socket} = StrawberryWeb.TasksSocket.connect(%{}, %Phoenix.Socket{}, info)
    Accounts.session_user(token) |> Ecto.Changeset.change(role: :regular) |> Repo.update!()
    state = {%{}, socket}

    assert {:stop, {:shutdown, :unauthorized}, ^state} =
             StrawberryWeb.TasksSocket.handle_in({"", opcode: :text}, state)
  end

  test "logging out closes an already connected Tasks dashboard", %{conn: conn} do
    start_metrics()
    {owner, _token} = session(conn, :superuser)
    {:ok, view, _html} = live(owner, "/admin/tasks")
    assert response(delete(owner, "/admin/api/session"), 204) == ""
    assert_redirect(view, "https://my.matteing.com/tasks")
  end

  test "an idle Tasks connection loses access when its session expires", %{conn: conn} do
    start_metrics()
    {owner, token} = session(conn, :superuser)
    expires_at = DateTime.add(DateTime.utc_now(:second), 2)

    Repo.get_by!(Session, digest: :crypto.hash(:sha256, token))
    |> Ecto.Changeset.change(expires_at: expires_at)
    |> Repo.update!()

    {:ok, view, _html} = live(owner, "/admin/tasks")
    assert_redirect(view, "https://my.matteing.com/tasks", 2_500)
  end
end
