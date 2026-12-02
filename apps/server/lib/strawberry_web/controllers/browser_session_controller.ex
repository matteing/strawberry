defmodule StrawberryWeb.BrowserSessionController do
  use StrawberryWeb, :controller
  alias Strawberry.{Accounts, Apps}
  alias StrawberryWeb.BrowserSession

  plug StrawberryWeb.CredentialQuery, ~w(username password) when action == :create

  def show(conn, _) do
    session =
      case Accounts.active_session(get_session(conn, :session_token)) do
        nil ->
          %{user: nil, apps: [], expires_at: nil}

        {user, expires} ->
          apps =
            user |> Apps.visible_to() |> Enum.map(& &1.id)

          %{
            user: Map.take(user, [:id, :username, :role]),
            apps: apps ++ ["keys"] ++ if(user.role == :superuser, do: ["tasks"], else: []),
            expires_at: expires
          }
      end

    json(conn, Map.put(session, :csrf, Plug.CSRFProtection.get_csrf_token()))
  end

  def create(conn, _) do
    case BrowserSession.sign_in(conn, conn.body_params) do
      {:ok, conn} ->
        send_resp(conn, 204, "")

      {:limited, seconds} ->
        conn |> put_resp_header("retry-after", Integer.to_string(seconds)) |> send_resp(429, "")

      _ ->
        send_resp(conn, 401, "")
    end
  end

  def delete(conn, _), do: conn |> BrowserSession.sign_out() |> send_resp(204, "")
end
