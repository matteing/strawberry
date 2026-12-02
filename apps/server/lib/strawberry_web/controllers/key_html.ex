defmodule StrawberryWeb.KeyHTML do
  use StrawberryWeb, :html

  alias Strawberry.Apps

  def index(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active="keys">
      <.header>API keys</.header>
      <.panel :if={@secret} title="Your new key">
        <div class="space-y-2 py-4">
          <p>Copy your new key now. It is shown once.</p>
          <code id="new-api-key" class="block select-all break-all">{@secret}</code>
          <.button variant="secondary" type="button" data-copy-key>Copy key</.button>
          <span class="meta" role="status" data-copy-status></span>
        </div>
      </.panel>
      <.panel title="Your device keys">
        <p :if={@keys == []} class="py-4">You haven’t created any keys yet.</p>
        <ul :if={@keys != []}>
          <li :for={key <- @keys} id={"key-#{key.id}"} class="row">
            <div>
              <strong>{key.label}</strong>
              <p>{Apps.access_label(key.scopes, @apps)}</p>
              <p :if={key.minecraft_server_id} class="meta">
                Server <code>{key.minecraft_server_id}</code>
              </p>
              <p class="meta"><code>stb_{key.prefix}…</code> · {key_status(key)}</p>
            </div>
            <details :if={is_nil(key.revoked_at)} class="max-w-full">
              <summary class="quiet">Revoke<span class="sr-only">{key.label}</span></summary>
              <.form
                for={to_form(%{})}
                id={"revoke-#{key.id}"}
                action={~p"/admin/keys/#{key.id}/revoke"}
                class="stack pb-2"
              >
                <p>
                  Revoking <strong>{key.label}</strong>
                  will stop API requests and disconnect devices using this key.
                </p>
                <.button variant="secondary">Revoke {key.label}</.button>
              </.form>
            </details>
          </li>
        </ul>
      </.panel>
      <.panel title="Create a key">
        <p :if={@error} class="notice" role="alert">{@error}</p>
        <.form :let={form} for={to_form(%{})} id="new-key" action={~p"/admin/keys"} class="stack py-4">
          <.input id="key-label" field={form[:label]} label="Device name" maxlength="80" required />
          <fieldset id="key-scopes" class="space-y-3">
            <legend>Permissions</legend>
            <fieldset :for={app <- Apps.visible_to(@current_user, @apps)}>
              <legend>{app.name}</legend>
              <label :for={scope <- app.scopes} class="block">
                <input type="checkbox" name="scopes[]" value={scope} /> <code>{scope}</code>
              </label>
            </fieldset>
          </fieldset>
          <.input
            :if={@current_user.role == :superuser}
            id="key-server"
            type="select"
            name="server_id"
            label="Server for Minecraft read or write"
            value=""
            options={[{"No server", ""} | Enum.map(@servers, &{&1.name, &1.id})]}
          />
          <fieldset :if={@commutes != []}>
            <legend>Commutes for Muni read access</legend>
            <label :for={c <- @commutes} class="block"><input
              type="checkbox"
              name="commute_ids[]"
              value={c.id}
            /> {c.label}</label>
          </fieldset>
          <.input
            id="key-lifetime"
            type="select"
            name="lifetime"
            label="Expires"
            options={[{"In 90 days", "90"}, {"In 30 days", "30"}, {"Never", "never"}]}
            value="90"
          />
          <.button>Create key</.button>
        </.form>
      </.panel>
    </Layouts.app>
    """
  end

  def key_status(%{revoked_at: time}) when not is_nil(time), do: "Revoked"
  def key_status(%{expires_at: nil}), do: "No expiry"

  def key_status(%{expires_at: time}) do
    if DateTime.compare(time, DateTime.utc_now()) == :gt,
      do: "Expires #{Calendar.strftime(time, "%b %d, %Y")} (UTC)",
      else: "Expired"
  end
end
