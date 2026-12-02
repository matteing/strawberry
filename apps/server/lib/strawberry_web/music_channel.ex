defmodule StrawberryWeb.MusicChannel do
  use StrawberryWeb, :channel
  alias Strawberry.{Accounts, Music}
  alias Strawberry.Access
  alias Strawberry.Music.Snapshot

  @impl true
  def join("music:public", _, socket) do
    if authorized?(socket) do
      Phoenix.PubSub.subscribe(Strawberry.PubSub, Music.topic(socket.assigns.actor.user_id))
      snapshot = Snapshot.build(Music.account(socket.assigns.actor.user_id))
      Process.send_after(self(), :check_access, 30_000)
      {:ok, snapshot, remember(socket, snapshot)}
    else
      {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_info(:check_access, socket) do
    if authorized?(socket) do
      Process.send_after(self(), :check_access, 30_000)
      {:noreply, socket}
    else
      {:stop, :normal, socket}
    end
  end

  def handle_info({:expiry, revision}, %{assigns: %{revision: revision}} = socket) do
    deliver(Snapshot.build(Music.account(socket.assigns.actor.user_id)), socket)
  end

  def handle_info({:expiry, _}, socket), do: {:noreply, socket}
  def handle_info({:music_snapshot, snapshot}, socket), do: deliver(snapshot, socket)

  defp deliver(snapshot, socket) do
    cond do
      expired?(socket) ->
        {:stop, :normal, socket}

      snapshot.current.revision < socket.assigns.revision ->
        {:noreply, socket}

      snapshot.current.revision == socket.assigns.revision and
          DateTime.compare(snapshot.current.server_time, socket.assigns.server_time) != :gt ->
        {:noreply, socket}

      true ->
        push(socket, "snapshot", snapshot)
        {:noreply, remember(socket, snapshot)}
    end
  end

  defp remember(socket, %{current: current}) do
    if timer = socket.assigns[:expiry_timer], do: Process.cancel_timer(timer)

    timer =
      if current.playback do
        delay =
          max(1, DateTime.diff(current.playback.expires_at, DateTime.utc_now(), :millisecond) + 1)

        Process.send_after(self(), {:expiry, current.revision}, delay)
      end

    assign(socket,
      revision: current.revision,
      server_time: current.server_time,
      expiry_timer: timer
    )
  end

  defp expired?(socket),
    do:
      socket.assigns[:expires] != nil and
        socket.assigns.expires <= System.system_time(:millisecond)

  defp authorized?(socket) do
    with false <- expired?(socket),
         {:ok, actor} <- Accounts.refresh_key(socket.assigns.actor.key_id) do
      Access.allowed?(actor, "music", :subscribe)
    else
      _ -> false
    end
  end
end
