defmodule StrawberryWeb.AppAccessController do
  use StrawberryWeb, :controller

  alias Strawberry.Apps
  alias StrawberryWeb.ErrorJSON

  def read(conn, params), do: check(conn, params, :read)
  def write(conn, params), do: check(conn, params, :write)
  def missing(conn, _params), do: ErrorJSON.send(conn, 404)

  defp check(conn, %{"app" => app_id}, access) do
    with %{id: id} = app <- Apps.fetch(app_id),
         true <- allowed?(app, conn.assigns.actor.scopes, access) do
      json(conn, %{app: id, access: access})
    else
      nil -> ErrorJSON.send(conn, 404)
      false -> ErrorJSON.send(conn, 403)
    end
  end

  defp allowed?(app, scopes, :read), do: Apps.readable?(app, scopes)
  defp allowed?(app, scopes, :write), do: "#{app.id}:write" in scopes
end
