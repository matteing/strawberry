defmodule StrawberryWeb.MuniController do
  use StrawberryWeb, :controller
  alias Strawberry.Muni
  action_fallback StrawberryWeb.ApiFallbackController

  def index(conn, _) do
    with {:ok, commutes} <- Muni.list(conn.assigns.actor), do: json(conn, %{commutes: commutes})
  end

  def arrivals(conn, %{"id" => id}) do
    with {:ok, state} <- Muni.snapshot(conn.assigns.actor, id), do: json(conn, state)
  end
end
