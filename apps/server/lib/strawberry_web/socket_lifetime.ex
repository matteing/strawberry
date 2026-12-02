defmodule StrawberryWeb.SocketLifetime do
  @moduledoc false

  alias Strawberry.Accounts

  # Run after Phoenix subscribes to the key's disconnect topic so revocations
  # during the handshake are caught by either the refresh or a broadcast.
  def watch_key(key_id, ticket_deadline \\ nil) do
    case Accounts.refresh_key(key_id) do
      {:ok, %{expires_at: nil}} -> disconnect_at(ticket_deadline)
      {:ok, %{expires_at: expires_at}} -> disconnect_at(earliest(expires_at, ticket_deadline))
      :error -> disconnect_at(System.system_time(:millisecond))
    end
  rescue
    DBConnection.ConnectionError -> disconnect_at(System.system_time(:millisecond))
  end

  defp earliest(expires_at, nil), do: DateTime.to_unix(expires_at, :millisecond)

  defp earliest(expires_at, deadline),
    do: min(DateTime.to_unix(expires_at, :millisecond), deadline)

  defp disconnect_at(nil), do: :ok

  defp disconnect_at(deadline) do
    remaining = max(0, deadline - System.system_time(:millisecond))
    Process.send_after(self(), %Phoenix.Socket.Broadcast{event: "disconnect"}, remaining)
  end
end
