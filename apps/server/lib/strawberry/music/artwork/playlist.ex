defmodule Strawberry.Music.Artwork.Playlist do
  @moduledoc false

  def variants(body, url) do
    with ["#EXTM3U" | lines] <- lines(body) do
      streams =
        for ["#EXT-X-STREAM-INF:" <> attrs, path] <- Enum.chunk_every(lines, 2, 1, :discard),
            String.contains?(attrs, ~s(CODECS="avc1)),
            [_, width, height] <- [Regex.run(~r/(?:^|,)RESOLUTION=(\d+)x(\d+)(?:,|$)/, attrs)],
            width == height,
            [_, bitrate] <- [Regex.run(~r/(?:^|,)BANDWIDTH=(\d+)(?:,|$)/, attrs)],
            !String.starts_with?(path, "#"),
            link = resolve(url, path),
            do: {String.to_integer(width), String.to_integer(bitrate), link}

      case Enum.sort(streams) do
        [] ->
          :error

        [lowest | _] = sorted ->
          {_, _, standard} = Enum.find(sorted, lowest, fn {width, _, _} -> width in 480..720 end)
          {_, _, hq} = List.last(sorted)
          {:ok, {standard, hq}}
      end
    else
      _ -> :error
    end
  end

  # A playlist can use separate initialization and media files. Only expose an MP4
  # when the whole cover lives in one resource, as it does for Apple's byte-range VODs.
  def mp4(body, url) do
    with ["#EXTM3U" | lines] <- lines(body),
         true <- "#EXT-X-ENDLIST" in lines,
         false <- Enum.any?(lines, &String.starts_with?(&1, "#EXT-X-KEY:")),
         [file] when is_binary(file) <- media_files(lines, url),
         true <- String.ends_with?(URI.parse(file).path || "", ".mp4"),
         true <- Enum.all?(lines, &initialization_uses_file?(&1, url, file)) do
      {:ok, file}
    else
      _ -> :error
    end
  end

  defp media_files(lines, url) do
    lines
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Enum.map(&resolve(url, &1))
    |> Enum.uniq()
  end

  defp initialization_uses_file?("#EXT-X-MAP:" <> attrs, url, file) do
    case Regex.run(~r/\bURI="([^"]+)"/, attrs) do
      [_, path] -> resolve(url, path) == file
      _ -> false
    end
  end

  defp initialization_uses_file?(_line, _url, _file), do: true

  def resolve(base, ref) do
    case URI.new(ref) do
      {:ok, uri} -> base |> URI.merge(uri) |> URI.to_string()
      {:error, _} -> nil
    end
  rescue
    ArgumentError -> nil
  end

  defp lines(body), do: body |> String.split(~r/\r?\n/, trim: true) |> Enum.map(&String.trim/1)
end
