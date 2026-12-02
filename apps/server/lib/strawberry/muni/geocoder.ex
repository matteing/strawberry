defmodule Strawberry.Muni.Geocoder do
  @endpoint "https://geocoding.geo.census.gov/geocoder/locations/onelineaddress"
  def search(address) when byte_size(address) in 1..500 do
    request = Req.new(Application.get_env(:strawberry, :muni_geocoder_options, []))

    case Req.get(request,
           url: @endpoint,
           params: [address: address, benchmark: "Public_AR_Current", format: "json"],
           retry: false,
           redirect: false,
           receive_timeout: 6000
         ) do
      {:ok, %{status: 200, body: %{"result" => %{"addressMatches" => rows}}}}
      when is_list(rows) ->
        matches =
          for %{"matchedAddress" => label, "coordinates" => %{"x" => lon, "y" => lat}} <- rows,
              is_binary(label) and is_number(lat) and is_number(lon) and lat >= -90 and lat <= 90 and
                lon >= -180 and lon <= 180,
              do: %{label: label, latitude: lat, longitude: lon}

        {:ok, Enum.take(matches, 5)}

      _ ->
        {:error, :unavailable}
    end
  end

  def search(_), do: {:error, :invalid}
end
