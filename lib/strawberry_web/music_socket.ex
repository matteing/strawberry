defmodule StrawberryWeb.MusicSocket do
  @moduledoc "Browser transport limited to music snapshots and a short-lived ticket."
  use Phoenix.Socket, log: false
  alias Strawberry.{Accounts, Apps, RateLimit}
  alias StrawberryWeb.Endpoint

  channel "music:public", StrawberryWeb.MusicChannel
  @salt "strawberry:music:public:v1"
  @lifetime 120

  def ticket(actor) do
    expires = DateTime.utc_now() |> DateTime.add(@lifetime, :second)

    token =
      Phoenix.Token.sign(Endpoint, @salt, {actor.key_id, DateTime.to_unix(expires, :millisecond)})

    %{token: token, expires_at: expires, expires_in: @lifetime, topic: "music:public"}
  end

  def allowed_origin?(uri),
    do: URI.to_string(uri) == Application.fetch_env!(:strawberry, :music_website_origin)

  @impl true
  def connect(_, socket, %{auth_token: token, peer_data: %{address: ip}}) when is_binary(token) do
    with :ok <- RateLimit.check(:api_ip, ip),
         {:ok, {key_id, expires}} <-
           Phoenix.Token.verify(Endpoint, @salt, token, max_age: @lifetime),
         true <- expires > System.system_time(:millisecond),
         {:ok, actor} <- Accounts.refresh_key(key_id),
         true <- Apps.readable?(Apps.fetch("music"), actor.scopes) do
      {:ok, assign(socket, actor: actor, expires: expires)}
    else
      _ -> :error
    end
  end

  def connect(_, _, _), do: :error

  # init runs inside the upgraded transport, even if the client never joins.
  defoverridable init: 1
  @impl true
  def init({_state, socket} = transport) do
    remaining = max(0, socket.assigns.expires - System.system_time(:millisecond))
    Process.send_after(self(), %Phoenix.Socket.Broadcast{event: "disconnect"}, remaining)
    super(transport)
  end

  @impl true
  def id(socket), do: Accounts.socket_id(socket.assigns.actor.key_id)
end
