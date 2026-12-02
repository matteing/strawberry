defmodule StrawberryWeb.BrowserSession do
  import Plug.Conn
  alias Strawberry.{Accounts, RateLimit}

  def sign_in(conn, params) do
    username = params["username"]
    password = params["password"]

    with :ok <- RateLimit.check(:login, conn.remote_ip),
         :ok <- check_username(username),
         {:ok, user} <- Accounts.authenticate_user(username, password) do
      Accounts.delete_session(get_session(conn, :session_token))
      Plug.CSRFProtection.delete_csrf_token()

      conn =
        conn
        |> configure_session(renew: true)
        |> clear_session()
        |> put_session(:session_token, Accounts.create_session(user))

      {:ok, conn}
    end
  end

  def sign_out(conn) do
    Accounts.delete_session(get_session(conn, :session_token))
    Plug.CSRFProtection.delete_csrf_token()
    configure_session(conn, drop: true)
  end

  defp check_username(username) when is_binary(username) and byte_size(username) <= 64 do
    RateLimit.check(:login_user, String.downcase(String.trim(username)))
  end

  defp check_username(_), do: :error
end
