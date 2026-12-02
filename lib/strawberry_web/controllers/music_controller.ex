defmodule StrawberryWeb.MusicController do
  use StrawberryWeb, :controller
  alias Strawberry.Music
  alias Strawberry.Access
  alias Strawberry.Music.Snapshot
  alias StrawberryWeb.{ErrorJSON, MusicSocket}

  def action(conn, _options) do
    apply(__MODULE__, action_name(conn), [conn, conn.params])
  rescue
    DBConnection.ConnectionError -> ErrorJSON.send(conn, 503)
  end

  plug :authorize

  def snapshot(conn, _), do: json(conn, Snapshot.build(Music.account()))
  def current(conn, _), do: json(conn, Snapshot.build(Music.account()).current)
  def recent(conn, _), do: json(conn, Snapshot.build(Music.account()).recent)

  def history(conn, params) do
    case Music.history_page(params) do
      {:ok, page} -> json(conn, page)
      {:error, :invalid_input} -> ErrorJSON.send(conn, 422)
    end
  end

  def ticket(conn, _), do: json(conn, MusicSocket.ticket(conn.assigns.actor))

  defp authorize(conn, _) do
    if Access.allowed?(conn.assigns.actor, "music", action_name(conn)),
      do: conn,
      else: ErrorJSON.send(conn, 403)
  end
end
