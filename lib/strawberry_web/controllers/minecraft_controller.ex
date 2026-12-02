defmodule StrawberryWeb.MinecraftController do
  use StrawberryWeb, :controller
  alias Strawberry.Minecraft
  alias StrawberryWeb.ErrorJSON

  def index(conn, _) do
    case Minecraft.directory(conn.assigns.actor) do
      {:ok, servers} -> json(conn, %{servers: servers})
      {:error, status} -> ErrorJSON.send(conn, status)
    end
  end

  def show(conn, %{"id" => id}) do
    case Minecraft.authorize(conn.assigns.actor, id, :read) do
      {:ok, id} -> json(conn, Minecraft.LiveState.read(id))
      {:error, status} -> ErrorJSON.send(conn, status)
    end
  end

  def update(conn, %{"id" => id}) do
    with {:ok, id} <- Minecraft.authorize(conn.assigns.actor, id, :write),
         :ok <- Minecraft.publish(id, conn.body_params) do
      send_resp(conn, 204, "")
    else
      {:error, status} -> ErrorJSON.send(conn, status)
    end
  end
end
