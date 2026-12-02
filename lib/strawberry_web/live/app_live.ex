defmodule StrawberryWeb.AppLive do
  use StrawberryWeb, :live_view

  alias Strawberry.Apps

  @impl true
  def mount(%{"app" => id}, _session, socket) do
    with %{name: _} = app <- Apps.fetch(id),
         [_ | _] <- Apps.presets(socket.assigns.current_user, app) do
      {:ok, assign(socket, :app, app)}
    else
      _ -> {:ok, redirect(socket, to: ~p"/admin")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active={@app.id}>
      <.header>{@app.name}</.header>
      <.panel title="API access">
        <div class="space-y-2 py-4">
          <p>Use an API key to verify this app’s REST and socket permissions.</p>
          <p><code>GET /v1/apps/{@app.id}/access</code></p>
          <p><code>POST /v1/apps/{@app.id}/access</code></p>
          <p><code>app:{@app.id}</code> socket topic</p>
          <.link href={~p"/admin"}>Manage API keys</.link>
        </div>
      </.panel>
    </Layouts.app>
    """
  end
end
