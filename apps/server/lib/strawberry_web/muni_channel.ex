defmodule StrawberryWeb.MuniChannel do
  use StrawberryWeb, :channel
  alias Strawberry.{Muni, Accounts}
  @impl true
  def join("muni:commute:" <> id, _, socket) do
    with {:ok, id} <- Ecto.UUID.cast(id) do
      Phoenix.PubSub.subscribe(Strawberry.PubSub, Muni.topic(id))

      with {:ok, state} <- snapshot(socket, id) do
        schedule()
        {:ok, state, assign(socket, id: id, revision: state.revision)}
      end
    else
      _ -> {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_info(:tick, socket) do
    schedule()
    handle_info(:refresh, socket)
  end

  def handle_info(:refresh, socket) do
    case snapshot(socket, socket.assigns.id) do
      {:ok, state} ->
        if state.revision > socket.assigns.revision, do: push(socket, "arrivals", state)
        {:noreply, assign(socket, :revision, state.revision)}

      _ ->
        {:stop, :normal, socket}
    end
  end

  defp schedule, do: Process.send_after(self(), :tick, 5000)

  defp snapshot(socket, id) do
    with {:ok, actor} <- Accounts.refresh_key(socket.assigns.actor.key_id),
         {:ok, state} <- Muni.snapshot(actor, id),
         do: {:ok, state},
         else: (_ -> {:error, %{reason: "forbidden"}})
  end
end
