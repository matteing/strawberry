defmodule Strawberry.Muni.Catalog do
  @external_resource "priv/muni/metro_stops.json"
  @stops @external_resource |> File.read!() |> Jason.decode!()
  @by_platform Map.new(@stops, &{{&1["route"], &1["code"]}, &1})
  def stops, do: @stops
  def stop(route, code), do: Map.get(@by_platform, {route, code})

  def valid_leg?(%{"route" => route, "code" => code, "direction" => dir} = leg)
      when is_binary(dir) do
    Map.keys(leg) -- ~w(route direction code alight) == [] and
      (leg["alight"] in [nil, ""] or (leg["alight"] != code and stop(route, leg["alight"]) != nil)) and
      stop(route, code) != nil and String.trim(dir) != "" and
      String.length(dir) <= 80
  end

  def valid_leg?(_), do: false

  def nearby(place) do
    Enum.sort_by(@stops, fn s ->
      (s["lat"] - place.latitude) ** 2 +
        ((s["lon"] - place.longitude) * :math.cos(place.latitude * :math.pi() / 180)) ** 2
    end)
  end
end
