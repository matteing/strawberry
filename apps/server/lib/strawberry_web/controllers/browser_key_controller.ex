defmodule StrawberryWeb.BrowserKeyController do
  use StrawberryWeb, :controller
  alias Strawberry.{Accounts, Apps, Minecraft, Muni}
  alias StrawberryWeb.ErrorJSON

  def index(conn, _) do
    user = conn.assigns.actor
    admin = user.role == :superuser

    json(conn, %{
      keys: Enum.map(Accounts.list_keys(user), &key_json/1),
      apps: Enum.map(Apps.visible_to(user), &Map.take(&1, [:id, :name, :scopes])),
      metric_hosts: Strawberry.Metrics.hosts(user),
      servers:
        if(admin, do: Enum.map(Minecraft.servers(user), &Map.take(&1, [:id, :name])), else: []),
      commutes:
        if(admin, do: Enum.map(Muni.commutes(user), &Map.take(&1, [:id, :label])), else: [])
    })
  end

  def create(conn, params) do
    attrs = %{
      label: params["label"],
      scopes: params["scopes"],
      lifetime: params["lifetime"],
      metric_host_id: params["metric_host_id"],
      server_id: params["server_id"],
      commute_ids: Map.get(params, "commute_ids", [])
    }

    case Accounts.create_key(conn.assigns.actor, attrs) do
      {:ok, {key, secret}} ->
        conn |> put_status(201) |> json(%{key: key_json(key), secret: secret})

      {:error, :forbidden} ->
        ErrorJSON.send(conn, 403)

      {:error, %Ecto.Changeset{errors: [minecraft_server_id: _]}} ->
        ErrorJSON.send(conn, 409)

      {:error, _} ->
        ErrorJSON.send(conn, 422)
    end
  end

  def revoke(conn, %{"id" => id}) do
    case Accounts.revoke_key(conn.assigns.actor, id) do
      :ok -> send_resp(conn, 204, "")
      {:error, :not_found} -> ErrorJSON.send(conn, 404)
    end
  end

  defp key_json(key),
    do:
      Map.take(key, [
        :id,
        :label,
        :prefix,
        :scopes,
        :expires_at,
        :revoked_at,
        :minecraft_server_id,
        :metric_host_id
      ])
end
