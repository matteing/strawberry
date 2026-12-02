defmodule StrawberryWeb.KeyController do
  use StrawberryWeb, :controller

  alias Strawberry.{Accounts, Apps}

  def index(conn, _params), do: show_keys(conn)

  def create(conn, params) do
    user = conn.assigns.current_user

    result =
      with grant when is_binary(grant) <- params["grant"],
           [app, preset] <- String.split(grant, "/", parts: 2) do
        Accounts.create_key(user, app, preset, params["label"], params["lifetime"])
      else
        _ -> {:error, :invalid_grant}
      end

    case result do
      {:ok, {_key, secret}} ->
        conn |> put_status(:created) |> show_keys(secret: secret)

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> show_keys(error: "This key is outside your permissions.")

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> show_keys(error: "Enter a label and choose a valid lifetime.")
    end
  end

  def revoke(conn, %{"id" => id}) do
    case Accounts.revoke_key(conn.assigns.current_user, id) do
      :ok -> redirect(conn, to: ~p"/admin")
      {:error, :not_found} -> send_resp(conn, :not_found, "Key not found")
    end
  end

  defp show_keys(conn, options \\ []) do
    user = conn.assigns.current_user

    options =
      Keyword.merge(
        [
          current_user: user,
          keys: Accounts.list_keys(user),
          apps: Apps.installed(),
          secret: nil,
          error: nil
        ],
        options
      )

    render(conn, :index, options)
  end
end
