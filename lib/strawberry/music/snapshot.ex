defmodule Strawberry.Music.Snapshot do
  @moduledoc "Time-bounded music data shared by REST and the public music channel."
  alias Strawberry.Music

  @track_fields ~w(id type name artist album album_artist duration_ms artwork_url url catalog_id album_id album_url preview_url artwork_color)
  def track(metadata), do: Map.take(metadata, @track_fields)

  def build(account, now \\ DateTime.utc_now()) do
    age = account.last_success_at && DateTime.diff(now, account.last_success_at, :millisecond)
    available = is_integer(age) and age in 0..299_999

    common = %{
      server_time: now,
      revision: account.revision,
      sync_status: account.status,
      last_success_at: account.last_success_at
    }

    playback =
      if estimate = Music.current_playback(account, now) do
        %{estimate | track: track(estimate.track)}
      end

    tracks =
      if available, do: Enum.map(Enum.take(account.recent["tracks"], 30), &track/1), else: []

    %{
      current: Map.put(common, :playback, playback),
      recent:
        Map.merge(common, %{
          tracks: tracks,
          unavailable: !available,
          stale: available and age >= 30_000
        })
    }
  end
end
