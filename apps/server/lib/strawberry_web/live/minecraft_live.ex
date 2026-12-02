defmodule StrawberryWeb.MinecraftLive do
  use StrawberryWeb, :live_view
  alias Strawberry.Minecraft
  alias Strawberry.Minecraft.LiveState
  alias StrawberryWeb.Endpoint

  @impl true
  def mount(params, _session, socket) do
    user = socket.assigns.current_user
    socket = assign(socket, secret: nil, config: nil, form: to_form(%{}))

    if Minecraft.operator?(user) do
      load(params, user, socket)
    else
      {:ok, redirect(socket, to: ~p"/admin")}
    end
  end

  defp load(%{"id" => id}, user, socket) do
    case Minecraft.fetch(user, id) do
      {:ok, server} ->
        subscribe(socket, LiveState.topic(server.id))
        {:ok, socket |> assign(server: server, state: LiveState.read(id)) |> refresh_keys()}

      _ ->
        {:ok, redirect(socket, to: ~p"/admin/minecraft")}
    end
  end

  defp load(_, user, socket) do
    subscribe(socket, owner_topic(user))
    socket = socket |> assign(:registrations, %{}) |> stream(:servers, [])
    {:ok, Enum.reduce(Minecraft.servers(user), socket, &watch_server/2)}
  end

  defp subscribe(socket, topic) do
    if connected?(socket), do: Endpoint.subscribe(topic)
  end

  defp owner_topic(user), do: "minecraft:owner:" <> user.id

  defp watch_server(server, socket) do
    subscribe(socket, LiveState.topic(server.id))
    remember_server(socket, server)
  end

  defp remember_server(socket, server) do
    stream_insert(socket, :servers, Map.put(server, :state, LiveState.read(server.id)))
    |> update(:registrations, &Map.put(&1, server.id, server))
  end

  defp refresh_keys(socket),
    do: stream(socket, :keys, Minecraft.keys(socket.assigns.server), reset: true)

  @impl true
  def handle_info(%Phoenix.Socket.Broadcast{event: "created", payload: server}, socket),
    do: {:noreply, watch_server(server, socket)}

  def handle_info(%Phoenix.Socket.Broadcast{event: "address_updated", payload: server}, socket),
    do: {:noreply, remember_server(socket, server)}

  def handle_info(
        %Phoenix.Socket.Broadcast{topic: "minecraft:updates:" <> id, payload: state},
        socket
      ) do
    case socket.assigns.live_action do
      :show ->
        if state.revision > socket.assigns.state.revision,
          do: {:noreply, assign(socket, :state, state)},
          else: {:noreply, socket}

      :index ->
        {:noreply,
         stream_insert(
           socket,
           :servers,
           Map.put(Map.fetch!(socket.assigns.registrations, id), :state, state)
         )}
    end
  end

  @impl true
  def handle_event(
        "create",
        %{"name" => name, "lifetime" => lifetime},
        %{assigns: %{live_action: :index}} = socket
      ) do
    user = socket.assigns.current_user

    case Minecraft.create(user, name, lifetime) do
      {:ok, {server, token}} ->
        Endpoint.broadcast(owner_topic(user), "created", server)
        {:noreply, show_config(socket, server, token)}

      _ ->
        failure(socket)
    end
  end

  def handle_event(
        "address",
        %{"join_address" => address},
        %{assigns: %{server: server}} = socket
      ) do
    case Minecraft.update_address(socket.assigns.current_user, server.id, address) do
      {:ok, saved} ->
        Endpoint.broadcast(owner_topic(socket.assigns.current_user), "address_updated", saved)
        {:noreply, socket |> assign(:server, saved) |> put_flash(:info, "Join address saved.")}

      _ ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Enter a host and optional port, such as play.example.com:25565."
         )}
    end
  end

  def handle_event("rotate", %{"lifetime" => lifetime}, %{assigns: %{server: server}} = socket) do
    case Minecraft.rotate(socket.assigns.current_user, server, lifetime) do
      {:ok, token} -> {:noreply, socket |> refresh_keys() |> show_config(server, token)}
      _ -> failure(socket)
    end
  end

  def handle_event(
        "reader",
        %{"label" => label, "lifetime" => lifetime},
        %{assigns: %{server: server}} = socket
      ) do
    case Minecraft.issue_reader(socket.assigns.current_user, server, label, lifetime) do
      {:ok, {_key, token}} ->
        {:noreply, socket |> refresh_keys() |> assign(secret: token, config: nil)}

      _ ->
        failure(socket)
    end
  end

  def handle_event("revoke", %{"id" => id}, %{assigns: %{server: server}} = socket) do
    case Minecraft.revoke_reader(socket.assigns.current_user, server, id) do
      :ok -> {:noreply, socket |> refresh_keys() |> assign(secret: nil, config: nil)}
      _ -> failure(socket)
    end
  end

  def handle_event(_, _, socket), do: failure(socket)

  defp failure(socket),
    do:
      {:noreply,
       put_flash(socket, :error, "Could not save this change. Check your input and access.")}

  defp show_config(socket, server, token) do
    config =
      "endpoint: #{Endpoint.url()}\nserver-id: #{server.id}\nwriter-key: #{token}\ninterval-ticks: 20"

    assign(socket, config: config, secret: nil)
  end

  defp lifetime(assigns) do
    ~H"""
    <.input
      id={@id}
      type="select"
      name="lifetime"
      label="Key expires"
      options={[{"In 90 days", "90"}, {"In 30 days", "30"}, {"Never", "never"}]}
      value="90"
    />
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active="minecraft">
      <.header>{if @live_action == :index, do: "Minecraft", else: @server.name}</.header>
      <.panel
        :if={@config || @secret}
        title={if @config, do: "Plugin configuration", else: "Reader key"}
      >
        <p>Copy this now. The key is shown once.</p>
        <pre class="whitespace-pre-wrap break-all select-all" id="new-api-key">{@config || @secret}</pre>
        <.button type="button" variant="secondary" data-copy-key>Copy</.button>
        <span role="status" data-copy-status></span>
      </.panel>
      <%= if @live_action == :index do %>
        <.panel title="Servers">
          <div id="servers" phx-update="stream">
            <p id="no-minecraft-servers" class="hidden only:block">
              Create a server to connect your first plugin.
            </p>
            <div :for={{dom_id, server} <- @streams.servers} id={dom_id} class="row">
              <div>
                <.link navigate={~p"/admin/minecraft/servers/#{server.id}"}>{server.name}</.link>
                <p :if={server.join_address} class="meta">{server.join_address}</p>
                <p :if={server.state.snapshot && server.state.snapshot["motd"]}>
                  {server.state.snapshot["motd"]}
                </p>
              </div>
              <span>{server.state.status} {if server.state.snapshot,
                do:
                  "· #{server.state.snapshot["online"]}/#{server.state.snapshot["capacity"]} players · #{server.state.received_at}"}</span>
            </div>
          </div>
        </.panel>
        <.panel title="Create server">
          <.form for={@form} id="create-server" phx-submit="create" class="stack py-4">
            <.input field={@form[:name]} id="server-name" label="Server name" required maxlength="64" />
            <.lifetime id="writer-lifetime" />
            <.button>Create server and writer key</.button>
          </.form>
        </.panel>
      <% else %>
        <.link navigate={~p"/admin/minecraft"}>All servers</.link>
        <.panel title="Live state">
          <p id="server-state" role="status">
            {@state.status} · {@state.received_at || "Awaiting first report"}
          </p>
          <dl :if={@state.snapshot}>
            <dt>Players</dt><dd>{@state.snapshot["online"]} / {@state.snapshot["capacity"]}</dd>
            <dt>Ticks per second</dt><dd>{@state.snapshot["tps"]}</dd>
            <dt>World time</dt><dd>{@state.snapshot["world_time"]}</dd>
          </dl>
        </.panel>
        <.panel title="Server directory">
          <p :if={@state.snapshot && @state.snapshot["motd"]}>{@state.snapshot["motd"]}</p>
          <.form for={@form} id="join-address" phx-submit="address" class="stack py-4">
            <.input
              id="join-host"
              field={@form[:join_address]}
              value={@server.join_address}
              label="Join address"
              placeholder="play.example.com:25565"
              maxlength="255"
            />
            <.button>Save address</.button>
          </.form>
        </.panel>
        <.panel title="Connect Paper">
          <p>
            Install the Strawberry JAR in <code>plugins/</code>, start Paper once, then save the configuration in
            <code>plugins/Strawberry/config.yml</code>
            and restart.
          </p>
          <p>Server ID <code>{@server.id}</code></p>
          <p>
            State endpoint
            <code>{Endpoint.url() <> ~p"/v1/minecraft/servers/#{@server.id}/state"}</code>
          </p>
          <.form for={@form} id="rotate-writer" phx-submit="rotate" class="stack py-4">
            <.lifetime id="rotate-lifetime" />
            <.button data-confirm="Replace the writer key? Update the plugin after rotation.">Rotate writer key</.button>
          </.form>
        </.panel>
        <.panel title="Server keys">
          <ul id="server-keys" phx-update="stream">
            <li :for={{dom_id, key} <- @streams.keys} id={dom_id} class="row">
              <div>
                <strong>{key.label}</strong><p class="meta">
                  stb_{key.prefix}… · {StrawberryWeb.KeyHTML.key_status(key)}
                </p>
              </div>
              <.button
                :if={
                  is_nil(key.revoked_at) and "minecraft:read" in key.scopes and
                    "minecraft:write" not in key.scopes
                }
                phx-click="revoke"
                phx-value-id={key.id}
                data-confirm="Revoke this key and all its permissions?"
              >Revoke reader</.button>
            </li>
          </ul>
          <.form for={@form} id="issue-reader" phx-submit="reader" class="stack py-4">
            <.input
              field={@form[:label]}
              id="reader-label"
              label="Reader name"
              required
              maxlength="80"
            />
            <.lifetime id="reader-lifetime" />
            <.button>Create reader key</.button>
          </.form>
        </.panel>
      <% end %>
    </Layouts.app>
    """
  end
end
