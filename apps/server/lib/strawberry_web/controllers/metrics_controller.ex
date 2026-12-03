defmodule StrawberryWeb.MetricsController do
  use StrawberryWeb, :controller
  alias Strawberry.{Access, Metrics}
  action_fallback StrawberryWeb.ApiFallbackController

  def index(conn, _), do: json(conn, %{hosts: Metrics.hosts(conn.assigns.actor)})

  def create(conn, _) do
    with {:ok, h} <-
           Metrics.register(
             conn.assigns.actor,
             conn.body_params["namespace"],
             conn.body_params["name"]
           ) do
      conn |> put_status(201) |> json(Map.take(h, [:id, :name, :namespace]))
    end
  end

  def report(conn, _) do
    actor = conn.assigns.actor

    with :ok <- permit(actor, :report),
         {:ok, _} <- Metrics.report(actor, conn.body_params),
         do: send_resp(conn, 204, "")
  end

  def latest(conn, _) do
    actor = conn.assigns.actor

    with :ok <- permit(actor, :read),
         {:ok, h} <- Metrics.host(actor.user_id, actor.metric_host_id),
         do:
           json(conn, %{
             host: Map.take(h, [:id, :name, :namespace]),
             readings: Metrics.snapshot(h)
           })
  end

  def history(conn, params) do
    actor = conn.assigns.actor

    with :ok <- permit(actor, :read),
         {:ok, h} <- Metrics.host(actor.user_id, actor.metric_host_id),
         {seconds, ""} when seconds in 1..900 <-
           Integer.parse(to_string_seconds(params["seconds"])),
         {:ok, readings} <- Metrics.history(h, params["metric"], seconds) do
      json(conn, %{host: Map.take(h, [:id, :name, :namespace]), readings: readings})
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_input}
    end
  end

  defp to_string_seconds(nil), do: "900"
  defp to_string_seconds(s) when is_binary(s) and byte_size(s) <= 3, do: s
  defp to_string_seconds(_), do: ""

  defp permit(actor, action),
    do: if(Access.allowed?(actor, "metrics", action), do: :ok, else: {:error, :forbidden})
end
