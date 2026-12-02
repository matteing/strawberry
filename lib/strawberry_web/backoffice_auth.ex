defmodule StrawberryWeb.BackofficeAuth do
  import Plug.Conn
  import Phoenix.Controller
  use StrawberryWeb, :verified_routes

  alias Strawberry.Accounts

  def init(options), do: options

  def call(conn, _options) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    case Accounts.session_user(get_session(conn, :session_token)) do
      nil -> conn |> redirect(to: ~p"/admin/login") |> halt()
      user -> assign(conn, :current_user, user)
    end
  end

  def on_mount(:default, _params, session, socket) do
    case Accounts.session_user(session["session_token"]) do
      nil -> {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/admin/login")}
      user -> {:cont, Phoenix.Component.assign(socket, :current_user, user)}
    end
  end
end
