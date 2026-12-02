defmodule Strawberry.Music.Playback do
  @moduledoc "Estimate playback from changes to the first track in Apple Music history."

  @freshness_ms 45_000

  def observe(account, head, started_at, finished_at, boot_id) do
    head_key = if head, do: "#{head["type"]}:#{head["id"]}"
    baseline? = is_nil(account.boot_id) or not fresh?(account.last_success_at, finished_at)
    state = %{head_key: head_key, boot_id: boot_id}

    cond do
      # A successful observation survives a process restart. Reauthorization clears it.
      baseline? or is_nil(head) ->
        {Map.merge(state, clear()), nil}

      head_key != account.head_key ->
        duration = head["duration_ms"]
        start = transition_time(account, finished_at, duration)
        {Map.merge(state, estimate(start, started_at, duration)), head}

      current?(account, finished_at) ->
        {Map.merge(
           state,
           estimate(account.estimated_started_at, started_at, account.playback_duration_ms)
         ), nil}

      true ->
        {Map.merge(state, clear()), nil}
    end
  end

  def current?(account, time) do
    not is_nil(account.estimated_started_at) and not is_nil(account.playback_expires_at) and
      DateTime.compare(time, account.estimated_started_at) != :lt and
      DateTime.compare(time, account.playback_expires_at) == :lt
  end

  def clear do
    %{estimated_started_at: nil, playback_expires_at: nil, playback_duration_ms: nil}
  end

  defp fresh?(nil, _time), do: false
  defp fresh?(last, time), do: DateTime.diff(time, last, :millisecond) in 0..(@freshness_ms - 1)

  # The change happened between observations. A natural track end inside that
  # window is our best hint. For skips, use the midpoint of the possible interval.
  defp transition_time(account, detected_at, duration) do
    elapsed = DateTime.diff(detected_at, account.last_success_at, :microsecond)
    window = if duration, do: min(elapsed, duration * 1000), else: elapsed
    earliest = DateTime.add(detected_at, -window, :microsecond)

    previous_end =
      if account.estimated_started_at && account.playback_duration_ms do
        DateTime.add(account.estimated_started_at, account.playback_duration_ms, :millisecond)
      end

    if previous_end && DateTime.compare(previous_end, earliest) == :gt &&
         DateTime.compare(previous_end, detected_at) != :gt do
      previous_end
    else
      DateTime.add(detected_at, -div(window, 2), :microsecond)
    end
  end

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
