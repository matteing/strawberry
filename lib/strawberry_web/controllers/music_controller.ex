defmodule StrawberryWeb.MusicController do
  use StrawberryWeb, :controller
  alias Strawberry.{Apps, Music}
  alias Strawberry.Music.Snapshot
  alias StrawberryWeb.{ErrorJSON, MusicSocket}

  def action(conn, _options) do
    apply(__MODULE__, action_name(conn), [conn, conn.params])
  rescue
    DBConnection.ConnectionError -> ErrorJSON.send(conn, 503)
  end

  plug :require_read

  def current(conn, _), do: json(conn, Snapshot.build(Music.account()).current)
  def recent(conn, _), do: json(conn, Snapshot.build(Music.account()).recent)

  def history(conn, params) do
    case Music.history_page(params) do
      {:ok, page} -> json(conn, page)
      {:error, :invalid_input} -> ErrorJSON.send(conn, 422)
    end
  end

  def ticket(conn, _), do: json(conn, MusicSocket.ticket(conn.assigns.actor))

  defp require_read(conn, _) do
    scopes = conn.assigns.actor.scopes

    allowed =
      if action_name(conn) == :history,
        do: "music:read" in scopes,
        else: Apps.readable?(Apps.fetch("music"), scopes)

    if allowed, do: conn, else: ErrorJSON.send(conn, 403)
  end
end
