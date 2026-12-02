defmodule StrawberryWeb.MinecraftController do
  use StrawberryWeb, :controller
  alias Strawberry.Minecraft

  action_fallback StrawberryWeb.ApiFallbackController

  def index(conn, _) do
    with {:ok, servers} <- Minecraft.directory(conn.assigns.actor),
         do: json(conn, %{servers: servers})
  end

  def show(conn, %{"id" => id}) do
    with {:ok, id} <- Minecraft.authorize(conn.assigns.actor, id, :read),
         do: json(conn, Minecraft.LiveState.read(id))
  end

  def update(conn, %{"id" => id}) do
    with {:ok, id} <- Minecraft.authorize(conn.assigns.actor, id, :write),
         :ok <- Minecraft.publish(id, conn.body_params),
         do: send_resp(conn, 204, "")
  end

  def report(conn, %{"id" => id}) do
    with {:ok, id} <- Minecraft.authorize(conn.assigns.actor, id, :write),
         :ok <- Minecraft.report(id, conn.body_params),
         do: send_resp(conn, 204, "")
  end
end
