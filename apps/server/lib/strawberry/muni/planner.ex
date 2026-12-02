defmodule Strawberry.Muni.Planner do
  @moduledoc "Ranks directed Metro rides by walking distance, rail distance, stops and transfers."
  alias Strawberry.Muni.Catalog

  @external_resource "priv/muni/metro_patterns.json"
  @patterns @external_resource |> File.read!() |> Jason.decode!()
  # Local metre projection at San Francisco's latitude.
  defp xy(lat, lon), do: {lon * 88_000, lat * 111_200}
  defp distance({x, y}, {a, b}), do: :math.sqrt((x - a) ** 2 + (y - b) ** 2)

  def suggest(origin, destination) do
    start = xy(origin.latitude, origin.longitude)
    finish = xy(destination.latitude, destination.longitude)
    rides = Enum.flat_map(@patterns, &rides/1)
    first = nearby(rides, :board, start)
    last = nearby(rides, :exit, finish)

    direct =
      for {ride, cost} <- first,
          walk = distance(ride.exit, finish),
          walk <= 1000,
          do: {cost + walk / 72, [ride.leg], nil}

    transfers =
      for {a, first_cost} <- first,
          {b, last_cost} <- last,
          a.leg["route"] != b.leg["route"],
          walk = distance(a.exit, b.board),
          walk <= 300,
          buffer = max(2, ceil(walk / 65) + 1),
          do: {first_cost + last_cost + buffer + 5, [a.leg, b.leg], buffer}

    case Enum.min(direct ++ transfers, fn -> nil end) do
      nil -> {:error, :no_route}
      {_, legs, buffer} -> {:ok, %{legs: legs, buffer_minutes: buffer}}
    end
  end

  defp nearby(rides, side, place) do
    for ride <- rides,
        walk = distance(Map.fetch!(ride, side), place),
        walk <= 1000,
        do: {ride, ride.minutes + walk / 72}
  end

  defp rides(%{"route" => route, "direction" => dir, "stops" => codes}) do
    {stops, _} =
      Enum.map_reduce(codes, {nil, 0}, fn code, {prior, total} ->
        stop = Catalog.stop(route, code)
        point = xy(stop["lat"], stop["lon"])
        total = if prior, do: total + distance(prior, point), else: 0
        {{code, point, total}, {point, total}}
      end)

    for {{board, from, start}, i} <- Enum.with_index(stops),
        {{alight, to, finish}, count} <- Enum.with_index(Enum.drop(stops, i + 1), 1) do
      %{
        board: from,
        exit: to,
        minutes: (finish - start) / 330 + count * 0.4,
        leg: %{"route" => route, "direction" => dir, "code" => board, "alight" => alight}
      }
    end
  end
end
