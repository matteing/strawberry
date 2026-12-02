defmodule StrawberryWeb.BackofficeAppsTest do
  use StrawberryWeb.ConnCase

  alias Strawberry.{Accounts, Repo}

  @mailbox_presets ~w(mailbox/read_write mailbox/write_only)
  @music_presets ~w(music/read_write music/write_only music/website)

  test "the regular user sees mailbox navigation and presets", %{conn: conn} do
    login = conn |> get(~p"/admin/login") |> html_response(200) |> LazyHTML.from_document()
    assert attributes(login, "a.brand", "href") == [~p"/"]

    {conn, _user} = sign_in(conn, :regular)
    page = conn |> get(~p"/admin") |> html_response(200) |> LazyHTML.from_document()

    assert attributes(page, "a.brand", "href") == [~p"/admin"]

    assert attributes(page, "nav[aria-label=Backoffice] a", "href") ==
             [~p"/admin", ~p"/admin/mailbox"]

    assert attributes(page, "#key-preset option", "value") == @mailbox_presets

    assert redirected_to(get(recycle(conn), ~p"/admin/apps/music")) == ~p"/admin"
  end

  test "the superuser sees all apps and labels for current and older keys", %{conn: conn} do
    {conn, user} = sign_in(conn, :superuser)
    {:ok, {website, _}} = Accounts.create_key(user, "music", "website", "Website", "never")
    {:ok, {older, _}} = Accounts.create_key(user, "mailbox", "write_only", "Older", "never")
    Repo.update!(Ecto.Changeset.change(older, scopes: ~w(retired:write retired:read)))

    page = conn |> get(~p"/admin") |> html_response(200) |> LazyHTML.from_document()

    assert attributes(page, "nav[aria-label=Backoffice] a", "href") ==
             [
               ~p"/admin",
               ~p"/admin/mailbox",
               ~p"/admin/music/connection",
               ~p"/admin/minecraft",
               ~p"/admin/tasks"
             ]

    assert attributes(page, "nav[aria-label=Backoffice] use", "href") ==
             Enum.map(
               ~w(keys mailbox music minecraft tasks),
               &("/images/strawberry-icons.svg#" <> &1)
             )

    assert attributes(page, "#key-preset optgroup", "label") == ["Mailbox", "Music", "Minecraft"]

    assert attributes(page, "#key-preset option", "value") ==
             @mailbox_presets ++ @music_presets ++ ["minecraft/directory"]

    assert text(page, "#key-#{website.id} p") =~ "Music · Website read only"
    assert text(page, "#key-#{older.id} p") =~ "retired:write, retired:read"

    fallback =
      conn
      |> recycle()
      |> get(~p"/admin/apps/mailbox")
      |> html_response(200)
      |> LazyHTML.from_document()

    assert text(fallback, "main") =~ "API access"
    assert redirected_to(get(recycle(conn), ~p"/admin/apps/missing")) == ~p"/admin"
  end

  test "tasks requires a superuser session on every dashboard route", %{conn: conn} do
    assert redirected_to(get(conn, "/admin/tasks")) == "/admin/login"
    regular = tasks_session(conn, :regular)
    assert response(get(regular, "/admin/tasks/jobs"), 403)
  end

  test "the owner can open the Oban dashboard", %{conn: conn} do
    owner = tasks_session(conn, :superuser)
    # Oban omits connectivity and metrics processes in manual testing mode.
    conf = %{Oban.config() | testing: :disabled}
    start_supervised!({Oban.Sonar, conf: conf, name: Oban.Registry.via(Oban, Oban.Sonar)})
    start_supervised!({Oban.Met, conf: conf})
    assert html_response(get(owner, "/admin/tasks"), 200) =~ "Oban"
  end

  defp tasks_session(conn, role) do
    {:ok, user} = Accounts.bootstrap_user(role, "task-reviewer", "local-test-password")
    init_test_session(conn, %{session_token: Accounts.create_session(user)})
  end

  defp sign_in(conn, role) do
    password = "local-test-password"
    {:ok, user} = Accounts.bootstrap_user(role, "app-reviewer", password)

    login = post(conn, ~p"/admin/login", %{username: "app-reviewer", password: password})
    assert redirected_to(login) == ~p"/admin"
    {recycle(login), user}
  end

  defp attributes(page, selector, name) do
    page
    |> LazyHTML.query(selector)
    |> LazyHTML.attributes()
    |> Enum.map(&(List.keyfind!(&1, name, 0) |> elem(1)))
  end

  defp text(page, selector), do: page |> LazyHTML.query(selector) |> LazyHTML.text()
end
