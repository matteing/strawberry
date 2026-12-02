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

  def snapshot(conn, %{"view" => "bar"}) do
    snapshot = Snapshot.build(Music.account(conn.assigns.actor.user_id))
    fields = ~w(id name artist artwork_url)
    playback = snapshot.current.playback
    current = if playback, do: %{track: Map.take(playback.track, fields)}
    tracks = snapshot.recent.tracks |> Enum.take(1) |> Enum.map(&Map.take(&1, fields))

    json(conn, %{
      current: %{playback: current, sync_status: snapshot.current.sync_status},
      recent: %{tracks: tracks, unavailable: snapshot.recent.unavailable}
    })
  end

  def snapshot(conn, _), do: json(conn, Snapshot.build(Music.account(conn.assigns.actor.user_id)))

  def current(conn, _),
    do: json(conn, Snapshot.build(Music.account(conn.assigns.actor.user_id)).current)

  def recent(conn, _),
    do: json(conn, Snapshot.build(Music.account(conn.assigns.actor.user_id)).recent)

  def bar_scene(conn, %{"track_id" => id}) when is_binary(id) and byte_size(id) in 1..256 do
    snapshot = Snapshot.build(Music.account(conn.assigns.actor.user_id))
    current = snapshot.current.playback

    visible =
      if current, do: [current.track | snapshot.recent.tracks], else: snapshot.recent.tracks

    case Enum.find(visible, &(&1["id"] == id)) do
      %{"artwork_url" => url} when is_binary(url) and url != "" ->
        case Strawberry.Music.BarScene.fetch(url) do
          {:ok, data} ->
            conn
            |> put_resp_header("cache-control", "private, no-store")
            |> put_resp_content_type("application/json")
            |> send_resp(200, data)

          :unavailable ->
            ErrorJSON.send(conn, 503)
        end

      _ ->
        ErrorJSON.send(conn, 404)
    end
  end

  def bar_scene(conn, _), do: ErrorJSON.send(conn, 422)

  def history(conn, params) do
    case Music.history_page(Music.account(conn.assigns.actor.user_id), params) do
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
