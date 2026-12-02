defmodule StrawberryWeb.StatusController do
  use StrawberryWeb, :controller
  alias Strawberry.Apps

  def show(conn, _params) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    try do
      services =
        for %{id: id, status: read} <- Apps.installed() do
          %{state: state, notices: notices} = read.()

          %{
            id: id,
            state: state,
            notices: Enum.map(notices, &Map.take(&1, [:id, :code, :message]))
          }
        end

      json(conn, %{services: services})
    rescue
      _ in [DBConnection.ConnectionError, Postgrex.Error] ->
        conn |> put_status(503) |> json(%{error: "Status unavailable"})
    end
  end
end
