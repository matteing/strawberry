defmodule Strawberry.Muni.Feed do
  use GenServer
  import Ecto.Query
  alias Strawberry.Muni.{Catalog, Commute, Provider}
  alias Strawberry.Repo

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def snapshot(c), do: GenServer.call(__MODULE__, {:snapshot, c})
  @impl true
  def init(_) do
    if Application.get_env(:strawberry, :muni_poll, true),
      do: Process.send_after(self(), :poll, 1000)

    {:ok, %{stops: %{}, boards: %{}, task: nil}}
  end

  @impl true
  def handle_call({:snapshot, c}, _, state) do
    board = board(c, state.stops, DateTime.utc_now(:second))

    versioned =
      case state.boards[c.id] do
        {_, ^board} = same -> same
        _ -> {System.unique_integer([:positive, :monotonic]), board}
      end

    {revision, _} = versioned
    {:reply, Map.put(board, :revision, revision), put_in(state.boards[c.id], versioned)}
  end

  @impl true
  def handle_info(:poll, %{task: ref} = state) when is_reference(ref), do: {:noreply, state}

  def handle_info(:poll, state) do
    task =
      Task.Supervisor.async_nolink(Strawberry.Muni.Tasks, fn ->
        configs = Repo.all(from c in Commute, select: {c.id, c.legs})
        codes = stop_codes(configs)

        results =
          Task.async_stream(codes, fn code -> {code, Provider.fetch(code)} end,
            max_concurrency: 4,
            timeout: 8000,
            on_timeout: :kill_task
          )

        {Enum.map(configs, &elem(&1, 0)), codes, for({:ok, result} <- results, do: result)}
      end)

    {:noreply, %{state | task: task.ref}}
  end

  def handle_info({ref, {ids, codes, results}}, %{task: ref} = state) do
    Process.demonitor(ref, [:flush])
    stops = merge(Map.take(state.stops, codes), results, DateTime.utc_now(:second))

    delay =
      if Enum.any?(results, &match?({_, {:error, :throttled}}, &1)), do: 60_000, else: 15_000

    Process.send_after(self(), :poll, delay)

    Enum.each(
      ids,
      &Phoenix.PubSub.broadcast(Strawberry.PubSub, Strawberry.Muni.topic(&1), :refresh)
    )

    {:noreply, %{state | stops: stops, boards: Map.take(state.boards, ids), task: nil}}
  end

  def handle_info({:DOWN, ref, _, _, _}, %{task: ref} = state) do
    Process.send_after(self(), :poll, 15_000)
    {:noreply, %{state | task: nil}}
  end

  def stop_codes(configs),
    do:
      for(
        {_, legs} <- configs,
        leg <- legs,
        code <- [leg["code"], leg["alight"]],
        is_binary(code) and code != "",
        not String.starts_with?(code, "terminal-"),
        uniq: true,
        do: code
      )

  def merge(cache, results, now) do
    Enum.reduce(results, cache, fn
      {code, {:ok, values}}, acc -> Map.put(acc, code, {now, values})
      _, acc -> acc
    end)
  end

  def board(c, stops, now) do
    legs =
      for {leg, pos} <- Enum.with_index(c.legs, 1) do
        %{"route" => route, "direction" => dir, "code" => code} = leg
        {success, values} = Map.get(stops, code, {nil, []})

        status =
          cond do
            is_nil(success) -> "waiting"
            DateTime.diff(now, success) >= 45 -> "stale"
            true -> "live"
          end

        predictions = matching(values, route, dir, now)
        times = Enum.map(predictions, &elem(&1, 2))
        arrivals = times |> Enum.uniq() |> Enum.sort(DateTime) |> Enum.map(&%{predicted_at: &1})
        transfer = transfer(c, pos, leg, predictions, stops, now, status)

        %{
          position: pos,
          route: route,
          direction: dir,
          stop: Catalog.stop(route, code)["stop"],
          status: status,
          last_success_at: success,
          arrivals: arrivals
        }
        |> Map.merge(transfer)
      end

    %{id: c.id, label: c.label, legs: legs}
  end

  defp matching(values, route, dir, now) do
    Enum.filter(values, fn {r, d, t, _, _} ->
      r == route and String.contains?(d, String.downcase(String.trim(dir))) and
        DateTime.after?(t, now)
    end)
  end

  defp transfer(%{buffer_minutes: nil}, _, _, _, _, _, _), do: %{}

  defp transfer(c, pos, leg, predictions, stops, now, status) do
    case Enum.at(c.legs, pos) do
      nil ->
        %{}

      next ->
        estimate =
          with "live" <- status,
               {_, _, board, trip, _} when trip not in [nil, ""] <-
                 Enum.min_by(predictions, &elem(&1, 2), DateTime, fn -> nil end),
               {alight_at, alights} <- stops[leg["alight"]],
               {next_at, departures} <- stops[next["code"]],
               true <- DateTime.diff(now, alight_at) < 45 and DateTime.diff(now, next_at) < 45,
               times =
                 for(
                   {r, _, t, ^trip, false} <- alights,
                   r == leg["route"] and DateTime.after?(t, board),
                   do: t
                 ),
               %DateTime{} = arrival <- Enum.min(times, DateTime, fn -> nil end),
               ready = DateTime.add(arrival, c.buffer_minutes, :minute),
               options =
                 for(
                   {_, _, t, _, true} <-
                     matching(departures, next["route"], next["direction"], now),
                   DateTime.after?(t, ready),
                   do: t
                 ),
               %DateTime{} = departure <- Enum.min(options, DateTime, fn -> nil end) do
            %{status: "feasible", departure_at: departure}
          else
            _ -> %{status: "unknown"}
          end

        %{transfer: estimate}
    end
  end
end
