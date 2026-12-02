defmodule StrawberryWeb.SessionController do
  use StrawberryWeb, :controller

  alias Strawberry.Accounts
  alias StrawberryWeb.BrowserSession

  plug :prevent_caching

  def new(conn, _params) do
    if Accounts.session_user(get_session(conn, :session_token)) do
      redirect(conn, to: ~p"/admin")
    else
      render(conn, :new, error: nil)
    end
  end

  def create(conn, params) do
    case BrowserSession.sign_in(conn, params) do
      {:ok, conn} ->
        redirect(conn, to: ~p"/admin")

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
    conn |> BrowserSession.sign_out() |> redirect(to: ~p"/admin/login")
  end

  defp prevent_caching(conn, _options), do: put_resp_header(conn, "cache-control", "no-store")
end
