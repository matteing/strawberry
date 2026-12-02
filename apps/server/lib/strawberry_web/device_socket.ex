defmodule StrawberryWeb.DeviceSocket do
  use Phoenix.Socket, log: false

  alias Strawberry.{Accounts, RateLimit}

  channel "muni:commute:*", StrawberryWeb.MuniChannel
  channel "minecraft:server:*", StrawberryWeb.MinecraftChannel
  channel "music:public", StrawberryWeb.MusicChannel
  channel "app:*", StrawberryWeb.AppChannel
  channel "mailbox:*", StrawberryWeb.AppChannel

  @impl true
  def connect(_params, socket, %{auth_token: token, peer_data: %{address: address}}) do
    with :ok <- RateLimit.check(:api_ip, address),
         {:ok, actor} <- Accounts.authenticate_key(token),
         :ok <- RateLimit.check(:api_key, actor.key_id) do
      {:ok, assign(socket, :actor, actor)}
    else
      _ -> :error
    end
  end

  def connect(_params, _socket, _info), do: :error

  defoverridable init: 1
  @impl true
  def init({_state, %{assigns: %{actor: actor}}} = transport) do
    {:ok, _} = initialized = super(transport)
    StrawberryWeb.SocketLifetime.watch_key(actor.key_id)
    initialized
  end

  @impl true
  def id(socket), do: Accounts.socket_id(socket.assigns.actor.key_id)
end
