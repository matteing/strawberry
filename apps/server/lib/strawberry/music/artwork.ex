defmodule Strawberry.Music.Artwork do
  @moduledoc "Resolve an Apple Music album's public square motion artwork."

  alias Strawberry.Music.Artwork.Playlist
  alias Strawberry.Music.DecoderCheck

  @album_host "music.apple.com"
  @video_host "mvod.itunes.apple.com"
  @catalog_id ~r/\A[1-9][0-9]{0,18}\z/
  @page_data ~r/<script\b[^>]*\bid="serialized-server-data"[^>]*>(.*?)<\/script>/s

  def lookup(params) do
    album = Map.get(params, "albumId")
    song = Map.get(params, "songId")

    cond do
      Enum.any?([album, song], &(!is_nil(&1) and !valid_id?(&1))) -> {:error, :invalid_id}
      album -> album_artwork(album)
      song -> with {:ok, id} <- song_album(song), do: album_artwork(id)
      true -> {:error, :invalid_id}
    end
  end

  defp valid_id?(value), do: is_binary(value) and Regex.match?(@catalog_id, value)

  defp song_album(id) do
    with {:ok, body} <- fetch("https://itunes.apple.com/lookup?country=us&id=#{id}", 0) do
      case decode_song_album(body, String.to_integer(id)) do
        :invalid ->
          DecoderCheck.record(%{
            song_lookup: {:error, "Expected lookup results with a collectionId"}
          })

          {:error, :upstream}

        result ->
          DecoderCheck.record(%{song_lookup: :ok})
          result
      end
    end
  end

  defp decode_song_album(body, track_id) do
    with {:ok, %{"results" => songs}} when is_list(songs) <- Jason.decode(body) do
      case Enum.find(songs, &match?(%{"trackId" => ^track_id}, &1)) do
        %{"collectionId" => album} when is_integer(album) and album > 0 ->
          {:ok, Integer.to_string(album)}

        nil when songs == [] ->
          {:error, :not_found}

        nil ->
          if Enum.all?(songs, &match?(%{"trackId" => _}, &1)),
            do: {:error, :not_found},
            else: :invalid

        _ ->
          :invalid
      end
    else
      _ -> :invalid
    end
  end

  defp album_artwork(id) do
    {result, checks} = inspect_album(id)
    DecoderCheck.record(checks)
    result
  end

  @doc "Resolve an album and return only observations from decoders that actually ran."
  def inspect_album(id) do
    case fetch("https://#{@album_host}/us/album/#{id}", 2) do
      {:ok, page} -> decode_album(page, id)
      error -> {error, %{}}
    end
  end

  defp decode_album(page, id) do
    case album_header(page, id) do
      {:ok, header} ->
        color = artwork_color(header["artwork"])
        {clips, checks} = square_cover(header["videoArtwork"])

        result =
          case clips do
            {:ok, clips} ->
              {:ok, Map.put(clips, :dominantColor, color)}

            {:error, _} when is_binary(color) ->
              {:ok, %{standard: nil, hq: nil, dominantColor: color, retryable: true}}

            error ->
              error
          end

        {result, Map.put(checks, :album_header, :ok)}

      error ->
        {error, %{album_header: {:error, "Expected serialized album detail header"}}}
    end
  end

  defp artwork_color(%{"dictionary" => %{"bgColor" => color}}) when is_binary(color) do
    if Regex.match?(~r/\A[0-9a-fA-F]{6}\z/, color), do: "#" <> String.downcase(color)
  end

  defp artwork_color(_), do: nil

  defp square_cover(nil), do: {{:ok, %{standard: nil, hq: nil}}, %{}}

  defp square_cover(%{"dictionary" => videos}) when is_map(videos) do
    case videos["motionSquareVideo1x1"] || videos["motionDetailSquare"] do
      nil ->
        square_cover(nil)

      %{"video" => url} when is_binary(url) ->
        if trusted?(url, @video_host) do
          {result, checks} = resolve_video(url)
          {result, Map.put(checks, :motion_artwork, :ok)}
        else
          invalid_motion()
        end

      _ ->
        invalid_motion()
    end
  end

  defp square_cover(_), do: invalid_motion()

  defp invalid_motion,
    do:
      {{:error, :upstream},
       %{motion_artwork: {:error, "Expected a trusted square motion video URL"}}}

  defp resolve_video(url) do
    with {:ok, master} <- fetch_video(url),
         {:ok, {standard, hq}} <- Playlist.variants(master, url) do
      {result, checks} = clips(standard, hq)
      {result, Map.put(checks, :master_playlist, :ok)}
    else
      :error ->
        {{:error, :upstream},
         %{master_playlist: {:error, "Expected square AVC variants in the master playlist"}}}

      error ->
        {error, %{}}
    end
  end

  defp clips(standard, hq) do
    case clip(standard, :standard_media) do
      {{:ok, preview}, checks} when standard == hq ->
        {{:ok, %{standard: preview, hq: preview}}, Map.put(checks, :hq_media, :ok)}

      {{:ok, preview}, checks} ->
        {full, hq_checks} = clip(hq, :hq_media)

        clips =
          case full do
            {:ok, full} -> %{standard: preview, hq: full}
            {:error, _} -> %{standard: preview, hq: preview, retryable: true}
          end

        {{:ok, clips}, Map.merge(checks, hq_checks)}

      error ->
        error
    end
  end

  # Match the requested album header so a recommendation's video never becomes the cover.
  defp album_header(page, id) do
    with [_, json] <- Regex.run(@page_data, page),
         {:ok, %{"data" => pages}} when is_list(pages) <- Jason.decode(json),
         [header | _] <-
           for(
             %{"data" => %{"sections" => sections}} <- pages,
             is_list(sections),
             %{"items" => items} <- sections,
             is_list(items),
             %{"id" => item_id} = item <- items,
             item_id == "album-detail-header - #{id}",
             do: item
           ) do
      {:ok, header}
    else
      _ -> {:error, :upstream}
    end
  end

  defp clip(url, stage) do
    case fetch_video(url) do
      {:ok, body} ->
        with {:ok, mp4} <- Playlist.mp4(body, url),
             true <- trusted?(mp4, @video_host) do
          {{:ok, mp4}, %{stage => :ok}}
        else
          _ ->
            {{:error, :upstream},
             %{stage => {:error, "Expected a finished playlist with one trusted MP4"}}}
        end

      error ->
        {error, %{}}
    end
  end

  defp fetch_video(url) do
    if trusted?(url, @video_host), do: fetch(url, 0), else: {:error, :upstream}
  end

  defp trusted?(url, host) when is_binary(url) do
    match?({:ok, %URI{scheme: "https", host: ^host, port: 443, userinfo: nil}}, URI.new(url)) and
      !String.contains?(url, "\\")
  end

  defp trusted?(_, _), do: false

  defp fetch(url, redirects) do
    opts = Application.get_env(:strawberry, :artwork_http_options, [])

    opts =
      Keyword.merge(opts,
        redirect: false,
        retry: false,
        decode_body: false,
        into: &collect_body/2,
        request_timeout: 5_000
      )

    case Req.get(url, opts) do
      {:ok, %{status: 200, body: {_, chunks}}} ->
        {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}

      {:ok, %{status: status} = res} when status in [301, 302, 307, 308] and redirects > 0 ->
        with [location] <- Req.Response.get_header(res, "location"),
             target <- Playlist.resolve(url, location),
             true <- trusted?(target, @album_host) do
          fetch(target, redirects - 1)
        else
          _ -> {:error, :upstream}
        end

      {:ok, %{status: 404}} ->
        {:error, :not_found}

      _ ->
        {:error, :upstream}
    end
  end

  defp collect_body({:data, chunk}, {req, res}) do
    {size, chunks} = if is_tuple(res.body), do: res.body, else: {0, []}
    size = size + byte_size(chunk)

    if size <= 4_000_000 do
      {:cont, {req, %{res | body: {size, [chunk | chunks]}}}}
    else
      {:halt, {req, %{res | body: :too_large}}}
    end
  end
end
