defmodule StrawberryWeb.AppAccessController do
  use StrawberryWeb, :controller

  alias Strawberry.{Apps, Mailbox, Minecraft}
  alias Strawberry.Music.Policy
  alias StrawberryWeb.ErrorJSON

  def read(conn, params), do: check(conn, params, :read)
  def write(conn, params), do: check(conn, params, :write)

  def capabilities(conn, %{"app" => id}) do
    actor = conn.assigns.actor

    case Apps.fetch(id) do
      nil ->
        ErrorJSON.send(conn, 404)

      _ ->
        operations = operations(id, actor)
        binding = if id == "minecraft", do: actor.minecraft_server_id
        json(conn, %{app: id, operations: operations, server_id: binding})
    end
  end

  defp operations("music", actor) do
    for action <- [:snapshot, :current, :recent, :artwork, :history, :ticket],
        Policy.allowed?({:rest, action}, actor),
        do: action
  end

  defp operations("minecraft", actor) do
    for action <- [:list, :read, :write], Minecraft.allowed?(actor, action), do: action
  end

  defp operations("mailbox", actor), do: Mailbox.operations(actor)
  defp operations(_, _actor), do: []

  defp check(conn, %{"app" => app_id}, access) do
    with %{id: id} = app <- Apps.fetch(app_id),
         true <- allowed?(app, conn.assigns.actor, access) do
      json(conn, %{app: id, access: access})
    else
      nil -> ErrorJSON.send(conn, 404)
      false -> ErrorJSON.send(conn, 403)
    end
  end

  defp allowed?(%{id: "minecraft"}, actor, :read),
    do: Minecraft.allowed?(actor, :list) or Minecraft.allowed?(actor, :read)

  defp allowed?(%{id: "music"}, actor, :read), do: Policy.allowed?(:access_read, actor)
  defp allowed?(%{id: "music"}, actor, :write), do: Policy.allowed?(:access_write, actor)
  defp allowed?(app, actor, :read), do: Apps.readable?(app, actor.scopes)
  defp allowed?(app, actor, :write), do: "#{app.id}:write" in actor.scopes
end
