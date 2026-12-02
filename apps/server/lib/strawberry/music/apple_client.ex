defmodule Strawberry.Music.AppleClient do
  @moduledoc "Apple Music history and developer token signing."

  @base_url "https://api.music.apple.com"
  @recent_params [
    limit: 30,
    types: "songs,library-songs",
    "include[songs]": "albums",
    "include[library-songs]": "albums,catalog"
  ]

  def developer_token(%{team_id: team_id, key_id: key_id, pem: pem}, origin \\ nil) do
    with %JOSE.JWK{} = key <- JOSE.JWK.from_pem(pem),
         {_, %{"kty" => "EC", "crv" => "P-256", "d" => _}} <- JOSE.JWK.to_map(key) do
      now = System.system_time(:second)
      claims = %{"iss" => team_id, "iat" => now, "exp" => now + 600}
      claims = if origin, do: Map.put(claims, "origin", [origin]), else: claims

      {_, token} =
        key
        |> JOSE.JWT.sign(%{"alg" => "ES256", "kid" => key_id}, claims)
        |> JOSE.JWS.compact()

      {:ok, token}
    else
      _ -> {:error, :signing_key}
    end
  rescue
    _ -> {:error, :signing_key}
  end

  def verify_signing_key(signing_key) do
    with {:ok, developer_token} <- developer_token(signing_key),
         {:ok, response} <- request("/v1/test", developer_token, [], []),
         {:ok, _body} <- parse_response(response) do
      :ok
    else
      {:error, :user_authorization} -> {:error, :signing_key}
      {:error, _reason} = error -> error
    end
  end

  def recent_tracks(signing_key, music_user_token) do
    with {:ok, developer_token} <- developer_token(signing_key),
         {:ok, response} <-
           request(
             "/v1/me/recent/played/tracks",
             developer_token,
             [{"music-user-token", music_user_token}],
             @recent_params
           ),
         {:ok, payload} <- parse_response(response) do
      normalize(payload)
    end
  end

  defp request(path, token, headers, params) do
    options = [
      url: @base_url <> path,
      headers: [{"authorization", "Bearer " <> token} | headers],
      params: params,
      # Apple can return 401 and then 200 for the identical authenticated GET.
      retry: fn _request, result -> match?(%Req.Response{status: 401}, result) end,
      max_retries: 3,
      retry_delay: fn count -> 250 * Integer.pow(2, count) end,
      decode_body: false,
      redirect: false,
      finch: [
        conn_opts: [transport_opts: [timeout: 4_000]],
        pool_timeout: 2_000,
        receive_timeout: 10_000,
        request_timeout: 12_000
      ]
    ]

    http_options = Application.get_env(:strawberry, :music_http_options, [])

    case Req.get(Keyword.merge(options, http_options)) do
      {:ok, response} -> {:ok, response}
      {:error, %Req.TransportError{reason: :timeout}} -> {:error, :upstream_timeout}
      {:error, _reason} -> {:error, :upstream_unavailable}
    end
  end

  defp parse_response(%{status: 200, body: body}), do: {:ok, body}
  defp parse_response(%{status: 401}), do: {:error, :developer_token_rejected}
  defp parse_response(%{status: 403}), do: {:error, :user_authorization}

  defp parse_response(%{status: 429} = response) do
    {:error, {:rate_limited, retry_after(Req.Response.get_header(response, "retry-after"))}}
  end

  defp parse_response(%{status: status}) when status in 500..599,
    do: {:error, :upstream_unavailable}

  defp parse_response(_response), do: {:error, :invalid_response}

  defp retry_after([header | _]) do
    case Integer.parse(header) do
      {seconds, ""} when seconds >= 0 and seconds <= 999_999_999 -> max(seconds, 1)
      _ -> retry_after_date(header)
    end
  end

  defp retry_after(_headers), do: 30

  defp retry_after_date(header) do
    with {date, time} <- :httpd_util.convert_request_date(String.to_charlist(header)),
         {:ok, naive} <- NaiveDateTime.new(Date.from_erl!(date), Time.from_erl!(time)) do
      deadline = DateTime.from_naive!(naive, "Etc/UTC")
      milliseconds = DateTime.diff(deadline, DateTime.utc_now(), :millisecond)
      max(div(milliseconds + 999, 1_000), 1)
    else
      _ -> 30
    end
  rescue
    _ -> 30
  end

  defp normalize(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, %{} = payload} -> normalize(payload)
      _ -> {:error, {:track_schema, "Expected a JSON object with a data array"}}
    end
  end

  defp normalize(%{"data" => rows}) when is_list(rows) do
    case Enum.reduce_while(Enum.take(rows, 30), [], fn row, tracks ->
           case track(row) do
             {:ok, track} -> {:cont, [track | tracks]}
             {:error, reason} -> {:halt, {:error, {:track_schema, reason}}}
           end
         end) do
      {:error, _} = error -> error
      tracks -> {:ok, Enum.reverse(tracks)}
    end
  end

  defp normalize(_payload), do: {:error, {:track_schema, "Expected a data array"}}

  defp track(
         %{
           "type" => type,
           "id" => id,
           "attributes" => %{"name" => name, "artistName" => artist} = attributes
         } = row
       )
       when type in ["songs", "library-songs"] and is_binary(id) and is_binary(name) and
              is_binary(artist) do
    if Enum.any?([id, name, artist], &(String.trim(&1) == "")) do
      {:error, "Expected nonempty id, name and artistName"}
    else
      album = related(row, "albums")
      info = map_or_empty(album["attributes"])

      catalog = related(row, "catalog")

      artwork =
        [nested(catalog, "attributes", "artwork"), info["artwork"], attributes["artwork"]]
        |> Enum.find(%{}, fn
          %{"url" => url} when is_binary(url) -> String.trim(url) != ""
          _ -> false
        end)

      preview = first_map(attributes["previews"])

      {:ok,
       %{
         "id" => id,
         "type" => type,
         "name" => name,
         "artist" => artist,
         "album" => text(info["name"]) || text(attributes["albumName"]),
         "duration_ms" => duration(attributes["durationInMillis"]),
         "artwork_url" => text(artwork["url"]),
         "url" => text(attributes["url"]),
         "catalog_id" =>
           text(nested(attributes, "playParams", "catalogId")) || if(type == "songs", do: id),
         "album_artist" => text(info["artistName"]),
         "album_url" => text(info["url"]),
         "artwork_color" => text(artwork["bgColor"]),
         "preview_url" => text(preview["url"]),
         "album_id" => text(album["id"])
       }}
    end
  end

  defp track(_row),
    do: {:error, "Expected song type, string id, attributes.name and attributes.artistName"}

  defp nested(parent, key, field) do
    case parent[key] do
      %{} = child -> child[field]
      _ -> nil
    end
  end

  defp related(row, relationship) do
    row
    |> Map.get("relationships")
    |> map_or_empty()
    |> nested(relationship, "data")
    |> first_map()
  end

  defp first_map([%{} = item | _]), do: item
  defp first_map(_), do: %{}

  defp map_or_empty(%{} = map), do: map
  defp map_or_empty(_), do: %{}

  defp text(value) when is_binary(value), do: value
  defp text(_value), do: nil

  defp duration(value) when is_number(value) and value >= 1 and value <= 604_800_000,
    do: round(value)

  defp duration(_value), do: nil
end
