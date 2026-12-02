defmodule StrawberryWeb.Router do
  use StrawberryWeb, :router

  import StrawberryWeb.RequireBearer, only: [require_actor: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {StrawberryWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :backoffice do
    plug StrawberryWeb.BackofficeAuth
  end

  get "/status", StrawberryWeb.StatusController, :show
  get "/readyz", StrawberryWeb.ReadinessController, :show

  scope "/", StrawberryWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/admin/login", SessionController, :new
    post "/admin/login", SessionController, :create
    post "/admin/logout", SessionController, :delete
  end

  scope "/admin", StrawberryWeb do
    pipe_through [:browser, :backoffice]

    get "/", KeyController, :index
    post "/keys", KeyController, :create
    post "/keys/:id/revoke", KeyController, :revoke

    get "/mailbox", MailboxAdminController, :index
    post "/mailbox/messages/:id/read", MailboxAdminController, :read
    get "/mailbox/phrases", MailboxAdminController, :phrases
    post "/mailbox/phrases", MailboxAdminController, :create_phrase
    post "/mailbox/phrases/:id", MailboxAdminController, :update_phrase
    post "/mailbox/phrases/:id/retire", MailboxAdminController, :retire_phrase

    get "/music/history", MusicAdminController, :history
    get "/music/connection", MusicAdminController, :index
    post "/music/connection/begin", MusicAdminController, :begin_authorization
    post "/music/connection/complete", MusicAdminController, :complete_authorization
    get "/music/connection/signing-key", MusicAdminController, :signing_key
    post "/music/connection/signing-key", MusicAdminController, :replace_signing_key

    live_session :backoffice, on_mount: StrawberryWeb.BackofficeAuth do
      live "/minecraft", MinecraftLive, :index
      live "/minecraft/servers/:id", MinecraftLive, :show
      live "/apps/:app", AppLive
    end
  end

  pipeline :superuser do
    plug StrawberryWeb.BackofficeAuth, :superuser
  end

  scope "/admin", StrawberryWeb do
    pipe_through [:browser, :backoffice, :superuser]

    live_session :muni_backoffice, on_mount: [{StrawberryWeb.BackofficeAuth, :superuser}] do
      live "/muni", MuniLive, :index
    end

    post "/muni/locations", MuniAdminController, :save_location
    post "/muni/commutes/:id/grants/:key/delete", MuniAdminController, :remove_grant
  end

  scope "/admin" do
    pipe_through [:browser, :backoffice, :superuser]
    import Oban.Web.Router
    oban_dashboard("/tasks", on_mount: [{StrawberryWeb.BackofficeAuth, :superuser}])
  end

  pipeline :jamos do
    plug :fetch_session
    plug :protect_from_forgery
  end

  pipeline :signed_in do
    plug :require_browser_actor
  end

  defp require_browser_actor(conn, _opts) do
    case Strawberry.Accounts.session_user(get_session(conn, :session_token)) do
      nil -> conn |> send_resp(401, "") |> halt()
      user -> assign(conn, :actor, user)
    end
  end

  scope "/admin/api", StrawberryWeb do
    pipe_through :jamos
    get "/session", BrowserSessionController, :show
    post "/session", BrowserSessionController, :create
    delete "/session", BrowserSessionController, :delete
  end

  scope "/admin/api", StrawberryWeb do
    pipe_through [:jamos, :signed_in]
    get "/muni/settings", BrowserSettingsController, :muni
    put "/muni/locations/:role", BrowserSettingsController, :location
    delete "/muni/locations/:role", BrowserSettingsController, :remove
    delete "/muni/grants/:id/:key", BrowserSettingsController, :ungrant
    get "/minecraft/settings", BrowserSettingsController, :servers
    post "/minecraft/servers", BrowserSettingsController, :register
    post "/minecraft/servers/:id", BrowserSettingsController, :server
    get "/music/history", BrowserSettingsController, :history
    get "/mailbox/phrases", BrowserSettingsController, :phrases
    post "/mailbox/phrases", BrowserSettingsController, :phrase
    put "/mailbox/phrases/:id", BrowserSettingsController, :phrase
    delete "/mailbox/phrases/:id", BrowserSettingsController, :retire
  end

  scope "/admin/api/music/connection", StrawberryWeb do
    pipe_through [:jamos, :signed_in]
    get "/", MusicAdminController, :settings
    post "/begin", MusicAdminController, :browser_begin
    post "/complete", MusicAdminController, :complete_authorization
    post "/signing-key", MusicAdminController, :save_key
  end

  scope "/admin/api/monitor", StrawberryWeb do
    pipe_through [:jamos, :signed_in]
    get "/music", BrowserMonitorController, :music
    get "/muni", BrowserMonitorController, :muni
    get "/minecraft", BrowserMonitorController, :minecraft
    get "/tasks", BrowserMonitorController, :tasks
  end

  scope "/admin/api/keys", StrawberryWeb do
    pipe_through [:jamos, :signed_in]
    get "/", BrowserKeyController, :index
    post "/", BrowserKeyController, :create
    delete "/:id", BrowserKeyController, :revoke
  end

  scope "/admin/api/mailbox", StrawberryWeb do
    pipe_through [:jamos, :signed_in]
    get "/events", MailboxEventsController, :index
    get "/messages", MailboxController, :index
    get "/messages/:id", MailboxController, :show
    put "/messages/:id/read", MailboxController, :read
  end

  pipeline :api do
    plug :require_actor
  end

  scope "/v1", StrawberryWeb do
    pipe_through :api

    get "/apps/:app/capabilities", AppAccessController, :capabilities
    get "/apps/:app/access", AppAccessController, :read
    post "/apps/:app/access", AppAccessController, :write
    get "/muni/commutes", MuniController, :index
    get "/muni/commutes/:id/arrivals", MuniController, :arrivals
    get "/minecraft/servers", MinecraftController, :index
    get "/minecraft/servers/:id/state", MinecraftController, :show

    post "/minecraft/servers/:id/reports", MinecraftController, :report,
      metadata: %{json_body: true}

    put "/minecraft/servers/:id/state", MinecraftController, :update, metadata: %{json_body: true}
    get "/music/artwork", MusicArtworkController, :show
    get "/music/bar-scene", MusicController, :bar_scene
    get "/music/snapshot", MusicController, :snapshot
    get "/music/current", MusicController, :current
    get "/music/recent", MusicController, :recent
    get "/music/history", MusicController, :history
    post "/music/socket-token", MusicController, :ticket
    get "/mailbox/recipients", MailboxController, :recipients
    get "/mailbox/phrases", MailboxController, :phrases
    get "/mailbox/messages/:id", MailboxController, :show
    get "/mailbox/messages", MailboxController, :index
    post "/mailbox/messages", MailboxController, :create, metadata: %{json_body: true}
    put "/mailbox/messages/:id/read", MailboxController, :read
    match :*, "/*path", ApiRouteController, :missing
  end
end
