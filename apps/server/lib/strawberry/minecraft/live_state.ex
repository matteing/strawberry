defmodule Strawberry.Minecraft.LiveState do
  @moduledoc "Latest snapshots for the single-node Strawberry release."
  use GenServer
  import Ecto.Query
  alias Strawberry.{Repo, Minecraft.Server}

  @nominal_tick_ms 50
  @missed_reports 3

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  def read(id), do: GenServer.call(__MODULE__, {:read, id})
  def publish(id, data, order), do: GenServer.call(__MODULE__, {:publish, id, data, order})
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

  def handle_call({:publish, id, data, order}, _, state) do
    if admit?(id, order), do: accept(id, data, state), else: {:reply, :ok, state}
  rescue
    DBConnection.ConnectionError -> {:reply, {:error, :unavailable}, state}
  end

  # Legacy publishers work until the first ordered report for this server.
  defp admit?(id, :legacy) do
    Repo.exists?(from s in Server, where: s.id == ^id and s.report_generation == 0)
  end

  defp admit?(id, {generation, sequence}) do
    query =
      from s in Server,
        where:
          s.id == ^id and
            (s.report_generation < ^generation or
               (s.report_generation == ^generation and s.report_sequence < ^sequence))

    {count, _} =
      Repo.update_all(query, set: [report_generation: generation, report_sequence: sequence])

    count == 1
  end

  defp accept(id, data, state) do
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
