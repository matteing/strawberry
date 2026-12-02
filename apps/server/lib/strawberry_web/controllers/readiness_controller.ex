defmodule StrawberryWeb.ReadinessController do
  use StrawberryWeb, :controller

  def show(conn, _params) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    case Ecto.Adapters.SQL.query(Strawberry.Repo, "SELECT 1", [], timeout: 1_000) do
      {:ok, _} -> send_resp(conn, 200, "ready")
      {:error, _} -> send_resp(conn, 503, "unavailable")
    end
  end
end
