defmodule StrawberryWeb.AppAccessController do
  use StrawberryWeb, :controller

  alias Strawberry.{Access, Apps}
  alias StrawberryWeb.ErrorJSON

  def read(conn, params), do: check(conn, params, :access_read, :read)
  def write(conn, params), do: check(conn, params, :access_write, :write)

  def capabilities(conn, %{"app" => id}) do
    actor = conn.assigns.actor

    case Apps.fetch(id) do
      nil ->
        ErrorJSON.send(conn, 404)

      app ->
        json(conn, Access.capabilities(actor, app))
    end
  end

  defp check(conn, %{"app" => app_id}, action, access) do
    actor = conn.assigns.actor

    with %{id: id} <- Apps.fetch(app_id),
         true <- Access.allowed?(actor, id, action, :key_binding) do
      json(conn, %{app: id, access: access})
    else
      nil -> ErrorJSON.send(conn, 404)
      false -> ErrorJSON.send(conn, 403)
    end
  end
end
