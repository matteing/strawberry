defmodule StrawberryWeb.MusicArtworkController do
  use StrawberryWeb, :controller

  alias Strawberry.Access
  alias Strawberry.Music.Artwork
  alias StrawberryWeb.ErrorJSON

  def show(conn, params) do
    conn = put_resp_header(conn, "cache-control", "private, no-store")

    with true <- Access.allowed?(conn.assigns.actor, "music", :artwork),
         {:ok, artwork} <- Artwork.lookup(params) do
      json(conn, artwork)
    else
      false -> ErrorJSON.send(conn, 403)
      {:error, :invalid_id} -> ErrorJSON.send(conn, 400)
      {:error, :not_found} -> ErrorJSON.send(conn, 404)
      {:error, :upstream} -> ErrorJSON.send(conn, 503)
    end
  end
end
