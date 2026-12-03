defmodule StrawberryWeb.MetricsSocket do
  use Phoenix.Socket, log: false
  alias Strawberry.Accounts
  channel "metrics:*", StrawberryWeb.MetricsChannel

  def allowed_origin?(uri),
    do:
      URI.to_string(uri) ==
        Application.get_env(:strawberry, :jamos_origin, "https://my.matteing.com")

  @impl true
  def connect(_, socket, %{session: %{"session_token" => token}}) do
    case Accounts.active_session(token) do
      {user, deadline} ->
        {:ok, assign(socket, owner: user.id, session: token, deadline: deadline)}

      _ ->
        :error
    end
  end

  def connect(_, _, _), do: :error

  defoverridable init: 1
  @impl true
  def init({_, socket} = transport) do
    initialized = super(transport)

    delay =
      if Accounts.session_user(socket.assigns.session),
        do: max(0, DateTime.diff(socket.assigns.deadline, DateTime.utc_now(), :millisecond)),
        else: 0

    Process.send_after(self(), %Phoenix.Socket.Broadcast{event: "disconnect"}, delay)
    initialized
  end

  @impl true
  def id(socket), do: Accounts.session_socket_id(socket.assigns.session)
end
