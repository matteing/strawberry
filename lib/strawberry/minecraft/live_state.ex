defmodule Strawberry.Minecraft.LiveState do
  @moduledoc "Latest snapshots for the single-node Strawberry release."
  use GenServer

  @nominal_tick_ms 50
  @missed_reports 3

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  def read(id), do: GenServer.call(__MODULE__, {:read, id})
  def publish(id, data), do: GenServer.call(__MODULE__, {:publish, id, data})
  def topic(id), do: "minecraft:updates:" <> id

  @impl true
  def init(state), do: {:ok, state}

  @impl true
  def handle_call({:read, id}, _, state) do
    entry =
      case state[id] do
        nil -> %{revision: 0, status: "waiting", received_at: nil, snapshot: nil}
        {entry, _, _} -> entry
      end

    {:reply, entry, state}
  end

  def handle_call({:publish, id, data}, _, state) do
    case state[id] do
      {_, timer, _} when is_reference(timer) -> Process.cancel_timer(timer)
      _ -> :ok
    end

    generation = make_ref()

    timer =
      Process.send_after(
        self(),
        {:stale, id, generation},
        data["interval_ticks"] * @nominal_tick_ms * @missed_reports
      )

    entry = %{
      revision: System.unique_integer([:positive, :monotonic]),
      status: "live",
      received_at: DateTime.utc_now(),
      snapshot: data
    }

    StrawberryWeb.Endpoint.broadcast(topic(id), "snapshot", entry)
    {:reply, :ok, Map.put(state, id, {entry, timer, generation})}
  end

  @impl true
  def handle_info({:stale, id, generation}, state) do
    case state[id] do
      {entry, _, ^generation} ->
        stale = %{
          entry
          | status: "stale",
            revision: System.unique_integer([:positive, :monotonic])
        }

        StrawberryWeb.Endpoint.broadcast(topic(id), "stale", stale)
        {:noreply, Map.put(state, id, {stale, nil, generation})}

      _ ->
        {:noreply, state}
    end
  end
end
