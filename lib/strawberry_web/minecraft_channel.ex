defmodule StrawberryWeb.MinecraftChannel do
  use StrawberryWeb, :channel
  alias Strawberry.{Accounts, Minecraft}
  alias Strawberry.Minecraft.LiveState

  @impl true
  def join("minecraft:server:" <> id, _, socket) do
    if authorized?(socket, id) do
      StrawberryWeb.Endpoint.subscribe(LiveState.topic(id))
      state = LiveState.read(id)
      schedule_access_check()
      {:ok, state, assign(socket, revision: state.revision, server_id: id)}
    else
      {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_info(:check_access, socket) do
    if authorized?(socket, socket.assigns.server_id) do
      schedule_access_check()
      {:noreply, socket}
    else
      {:stop, :normal, socket}
    end
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: event, payload: state}, socket) do
    if state.revision > socket.assigns.revision do
      push(socket, event, state)
      {:noreply, assign(socket, :revision, state.revision)}
    else
      {:noreply, socket}
    end
  end

  defp authorized?(socket, id) do
    with {:ok, actor} <- Accounts.refresh_key(socket.assigns.actor.key_id) do
      Minecraft.authorize(actor, id, :read) == {:ok, id}
    else
      :error -> false
    end
  end

  defp schedule_access_check, do: Process.send_after(self(), :check_access, 30_000)
end
