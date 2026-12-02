defmodule Strawberry.Music.Playback do
  @moduledoc "Estimate playback from changes to the first track in Apple Music history."

  @freshness_ms 45_000

  def observe(account, head, started_at, finished_at, boot_id) do
    head_key = if head, do: "#{head["type"]}:#{head["id"]}"
    baseline? = account.boot_id != boot_id or not fresh?(account.last_success_at, finished_at)
    state = %{head_key: head_key, boot_id: boot_id}

    cond do
      # After a restart or a polling gap, history cannot tell us when the head was played.
      baseline? or is_nil(head) ->
        {Map.merge(state, clear()), nil}

      head_key != account.head_key ->
        {Map.merge(state, estimate(finished_at, started_at, head["duration_ms"])), head}

      current?(account, finished_at, boot_id) ->
        {Map.merge(
           state,
           estimate(account.estimated_started_at, started_at, account.playback_duration_ms)
         ), nil}

      true ->
        {Map.merge(state, clear()), nil}
    end
  end

  def current?(account, time, boot_id) do
    account.boot_id == boot_id and not is_nil(account.playback_expires_at) and
      DateTime.compare(time, account.estimated_started_at) != :lt and
      DateTime.compare(time, account.playback_expires_at) == :lt
  end

  def clear do
    %{estimated_started_at: nil, playback_expires_at: nil, playback_duration_ms: nil}
  end

  defp fresh?(nil, _time), do: false
  defp fresh?(last, time), do: DateTime.diff(time, last, :millisecond) in 0..(@freshness_ms - 1)

  defp estimate(detected_at, poll_started_at, duration) do
    heartbeat_end = DateTime.add(poll_started_at, @freshness_ms, :millisecond)

    expires_at =
      if duration do
        Enum.min([DateTime.add(detected_at, duration, :millisecond), heartbeat_end], DateTime)
      else
        heartbeat_end
      end

    %{
      estimated_started_at: detected_at,
      playback_expires_at: expires_at,
      playback_duration_ms: duration
    }
  end
end
