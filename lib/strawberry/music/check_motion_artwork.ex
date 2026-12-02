defmodule Strawberry.Music.CheckMotionArtwork do
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  alias Strawberry.Music.{Artwork, DecoderCheck}

  @impl true
  def perform(%{inserted_at: inserted_at}) do
    [primary, backup] = Application.fetch_env!(:strawberry, :motion_reference_albums)

    checks =
      case inspect_reference(primary) do
        {:complete, checks} ->
          Map.merge(checks, %{primary_reference: :ok, reference_covers: :ok})

        first ->
          cross_check(first, inspect_reference(backup))
      end

    hour = div(DateTime.to_unix(inserted_at), 3600)
    {:ok, :recorded} = DecoderCheck.record(checks, {:probe, hour})
    :ok
  end

  defp cross_check({primary, first}, {backup, second}) do
    # A successful decode on either reference verifies that stage. Both must
    # exhibit the same parser error to count it towards a decoder notice.
    successes =
      for {stage, :ok} <- Map.to_list(first) ++ Map.to_list(second), into: %{}, do: {stage, :ok}

    failures =
      for {stage, {:error, _} = error} <- first,
          second[stage] == error,
          into: %{},
          do: {stage, error}

    checks = Map.merge(successes, failures)

    checks =
      if primary == :invalid do
        Map.put(
          checks,
          :primary_reference,
          {:error, "Primary reference no longer resolves completely"}
        )
      else
        checks
      end

    cond do
      backup == :complete ->
        Map.put(checks, :reference_covers, :ok)

      primary == :invalid and backup == :invalid and map_size(failures) == 0 ->
        Map.put(
          checks,
          :reference_covers,
          {:error, "Neither reference album resolved complete motion artwork"}
        )

      true ->
        checks
    end
  end

  defp inspect_reference(album) do
    {result, checks} = Artwork.inspect_album(album)

    case result do
      {:ok, %{standard: s, hq: h} = clips}
      when is_binary(s) and is_binary(h) and not is_map_key(clips, :retryable) ->
        {:complete, checks}

      {:ok, %{standard: nil} = clips} when not is_map_key(clips, :retryable) ->
        {:invalid, checks}

      {:error, :not_found} ->
        {:invalid, checks}

      _ ->
        if Enum.any?(checks, fn {_, v} -> match?({:error, _}, v) end),
          do: {:invalid, checks},
          else: {:unavailable, checks}
    end
  end
end
