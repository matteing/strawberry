defmodule StrawberryWeb.BackofficeAuth do
  import Plug.Conn
  import Phoenix.Controller
  use StrawberryWeb, :verified_routes

  alias Strawberry.Accounts

  def init(options), do: options

  def call(%{assigns: %{current_user: %{role: :superuser}}} = conn, :superuser), do: conn
  def call(conn, :superuser), do: conn |> send_resp(403, "Forbidden") |> halt()

  def call(conn, _options) do
    # Dashboard asset handlers set immutable caching when they send the response.
    conn = register_before_send(conn, &put_resp_header(&1, "cache-control", "no-store"))

    case Accounts.session_user(get_session(conn, :session_token)) do
      nil -> conn |> redirect(external: desktop()) |> halt()
      user -> assign(conn, :current_user, user)
    end
  end

  def on_mount(:superuser, params, session, socket) do
    case on_mount(:default, params, session, socket) do
      {:cont, %{assigns: %{current_user: %{role: :superuser}}}} = authorized -> authorized
      {:cont, socket} -> {:halt, Phoenix.LiveView.redirect(socket, external: desktop())}
      halted -> halted
    end
  end

  def on_mount(:default, _params, %{"session_token" => token}, socket) when is_binary(token) do
    topic = Accounts.session_socket_id(token)
    connected? = Phoenix.LiveView.connected?(socket)
    if connected?, do: StrawberryWeb.Endpoint.subscribe(topic)

    case Accounts.active_session(token) do
      nil ->
        {:halt, login_redirect(socket)}

      {user, expires_at} ->
        socket = Phoenix.Component.assign(socket, :current_user, user)
        socket = if connected?, do: watch_session(socket, topic, expires_at), else: socket
        {:cont, socket}
    end
  end

  def on_mount(:default, _params, _session, socket), do: {:halt, login_redirect(socket)}

  defp watch_session(socket, topic, expires_at) do
    remaining = max(0, DateTime.diff(expires_at, DateTime.utc_now(), :millisecond))
    Process.send_after(self(), :backoffice_session_expired, remaining)

    Phoenix.LiveView.attach_hook(socket, :backoffice_session, :handle_info, fn
      :backoffice_session_expired, socket ->
        {:halt, login_redirect(socket)}

      %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect"}, socket ->
        {:halt, login_redirect(socket)}

      _message, socket ->
        {:cont, socket}
    end)
  end

  defp desktop,
    do: Application.get_env(:strawberry, :jamos_origin, "https://my.matteing.com") <> "/tasks"

  defp login_redirect(socket), do: Phoenix.LiveView.redirect(socket, external: desktop())
end
