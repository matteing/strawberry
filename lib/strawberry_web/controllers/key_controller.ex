defmodule StrawberryWeb.KeyController do
  use StrawberryWeb, :controller

  alias Strawberry.{Accounts, Apps, Minecraft}

  def index(conn, _params), do: show_keys(conn)

  def create(conn, params) do
    user = conn.assigns.current_user

    case issue(user, params) do
      {:ok, {_key, secret}} ->
        conn |> put_status(:created) |> show_keys(secret: secret)

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> show_keys(error: "This key is outside your permissions.")

      {:error, %Ecto.Changeset{errors: [minecraft_server_id: _]}} ->
        conn
        |> put_status(:conflict)
        |> show_keys(error: "This server already has a publisher key.")

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> show_keys(
          error: "Choose permissions, a matching server if needed, a device name, and a lifetime."
        )
    end
  end

  defp issue(user, %{"scopes" => scopes} = params) do
    Accounts.create_key(user, %{
      scopes: scopes,
      label: params["label"],
      lifetime: params["lifetime"],
      commute_ids: Map.get(params, "commute_ids", []),
      server_id: params["server_id"]
    })
  end

  defp issue(user, %{"grant" => grant} = params) when is_binary(grant) do
    case String.split(grant, "/", parts: 2) do
      [app, preset] -> Accounts.create_key(user, app, preset, params["label"], params["lifetime"])
      _ -> {:error, :invalid_grant}
    end
  end

  defp issue(_, _), do: {:error, :invalid_scopes}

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
          commutes: if(user.role == :superuser, do: Strawberry.Muni.commutes(user), else: []),
          servers: if(user.role == :superuser, do: Minecraft.servers(user), else: []),
          apps: Apps.installed(),
          secret: nil,
          error: nil
        ],
        options
      )

    render(conn, :index, options)
  end
end
