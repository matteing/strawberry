defmodule StrawberryWeb.TasksSocket do
  use Phoenix.LiveView.Socket

  # Component events are dispatched directly to Oban LiveComponents. Check at
  # the transport so every inbound event, including a heartbeat, sees the current role.
  defoverridable handle_in: 2

  def handle_in(message, {_, socket} = state) do
    token = get_in(socket.private, [:connect_info, :session, "session_token"])

    case Strawberry.Accounts.session_user(token) do
      %{role: :superuser} -> super(message, state)
      _ -> {:stop, {:shutdown, :unauthorized}, state}
    end
  end
end
