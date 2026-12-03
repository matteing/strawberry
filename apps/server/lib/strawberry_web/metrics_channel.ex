defmodule StrawberryWeb.MetricsChannel do
  use StrawberryWeb, :channel
  alias Strawberry.{Access, Accounts, Metrics}

  def join("metrics:" <> id, _, socket) do
    with {:ok, owner} <- owner(socket.assigns, id),
         {:ok, h} <- Metrics.host(owner, id) do
      Phoenix.PubSub.subscribe(Strawberry.PubSub, Metrics.topic(owner, h.id))
      {:ok, %{readings: Metrics.snapshot(h)}, assign(socket, :host_id, h.id)}
    else
      _ -> {:error, %{reason: "unavailable"}}
    end
  end

  def handle_info({:readings, rows}, socket) do
    case owner(socket.assigns, socket.assigns.host_id) do
      {:ok, _} ->
        push(socket, "readings", %{readings: rows})
        {:noreply, socket}

      _ ->
        {:stop, :normal, socket}
    end
  end

  defp owner(%{session: session}, _) do
    case Accounts.session_user(session) do
      %{id: id} -> {:ok, id}
      _ -> :error
    end
  end

  defp owner(%{actor: %{key_id: key}}, id) do
    with {:ok, %{metric_host_id: ^id} = actor} <- Accounts.refresh_key(key),
         true <- Access.allowed?(actor, "metrics", :read),
         do: {:ok, actor.user_id},
         else: (_ -> :error)
  end
end
