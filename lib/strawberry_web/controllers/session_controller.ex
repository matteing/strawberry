defmodule StrawberryWeb.SessionController do
  use StrawberryWeb, :controller

  alias Strawberry.{Accounts, RateLimit}

  plug :prevent_caching

  def new(conn, _params) do
    if Accounts.session_user(get_session(conn, :session_token)) do
      redirect(conn, to: ~p"/admin")
    else
      render(conn, :new, error: nil)
    end
  end

  def create(conn, params) do
    username = params["username"]
    password = params["password"]

    with :ok <- RateLimit.check(:login, conn.remote_ip),
         :ok <- check_username(username),
         {:ok, user} <- Accounts.authenticate_user(username, password) do
      Accounts.delete_session(get_session(conn, :session_token))
      Plug.CSRFProtection.delete_csrf_token()

      conn
      |> configure_session(renew: true)
      |> clear_session()
      |> put_session(:session_token, Accounts.create_session(user))
      |> redirect(to: ~p"/admin")
    else
      {:limited, seconds} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(seconds))
        |> put_status(429)
        |> render(:new, error: "Too many attempts. Try again shortly.")

      _ ->
        conn |> put_status(401) |> render(:new, error: "Username or password is incorrect.")
    end
  end

  def delete(conn, _params) do
    Accounts.delete_session(get_session(conn, :session_token))
    conn |> configure_session(drop: true) |> redirect(to: ~p"/admin/login")
  end

  defp check_username(username) when is_binary(username) and byte_size(username) <= 64 do
    RateLimit.check(:login_user, String.downcase(String.trim(username)))
  end

  defp check_username(_), do: :error
  defp prevent_caching(conn, _options), do: put_resp_header(conn, "cache-control", "no-store")
end
