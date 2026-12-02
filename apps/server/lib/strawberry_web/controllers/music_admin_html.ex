defmodule StrawberryWeb.MusicAdminHTML do
  use StrawberryWeb, :html

  embed_templates "music_admin_html/*"

  defp time(nil), do: "—"
  defp time(value), do: Calendar.strftime(value, "%b %d, %Y at %H:%M:%S UTC")

  defp position(start) do
    seconds = max(0, DateTime.diff(DateTime.utc_now(), start))
    "#{div(seconds, 60)}:#{String.pad_leading(Integer.to_string(rem(seconds, 60)), 2, "0")}"
  end

  defp status_label(:healthy), do: "Connected"
  defp status_label(:scheduled), do: "Connected"
  defp status_label(:degraded), do: "Polling delayed"
  defp status_label(:disconnected), do: "Disconnected"
  defp status_label(_status), do: "Polling paused"

  defp status_message(:disconnected), do: "Add your Apple Music signing key to get started."
  defp status_message(:scheduled), do: "Connected. Waiting for the next poll."
  defp status_message(:healthy), do: nil
  defp status_message(:degraded), do: "Polling is delayed. Strawberry will retry."

  defp status_message(:needs_reauthorization),
    do: "Polling paused. Reconnect Apple Music to resume."

  defp status_message(:signing_key_error),
    do: "Apple rejected the signing key. Upload a valid key."

  defp status_message(:configuration_error),
    do: "Check the server’s Music encryption configuration."
end
