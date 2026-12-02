defmodule StrawberryWeb.AppAccessController do
  use StrawberryWeb, :controller

  alias Strawberry.Apps
  alias Strawberry.Music.Policy
  alias StrawberryWeb.ErrorJSON

  def read(conn, params), do: check(conn, params, :read)
  def write(conn, params), do: check(conn, params, :write)
  def missing(conn, _params), do: ErrorJSON.send(conn, 404)

  defp check(conn, %{"app" => app_id}, access) do
    with %{id: id} = app <- Apps.fetch(app_id),
         true <- allowed?(app, conn.assigns.actor, access) do
      json(conn, %{app: id, access: access})
    else
      nil -> ErrorJSON.send(conn, 404)
      false -> ErrorJSON.send(conn, 403)
    end
  end

  defp allowed?(%{id: "music"}, actor, :read), do: Policy.allowed?(:access_read, actor)
  defp allowed?(%{id: "music"}, actor, :write), do: Policy.allowed?(:access_write, actor)
  defp allowed?(app, actor, :read), do: Apps.readable?(app, actor.scopes)
  defp allowed?(app, actor, :write), do: "#{app.id}:write" in actor.scopes
end
