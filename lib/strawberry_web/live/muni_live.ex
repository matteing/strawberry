defmodule StrawberryWeb.MuniLive do
  use StrawberryWeb, :live_view
  alias Strawberry.Muni
  alias Strawberry.Muni.{Catalog, Place}

  @impl true
  def mount(_, _, socket), do: {:ok, socket |> assign(errors: %{}, versions: %{}) |> load()}

  defp load(socket) do
    user = socket.assigns.current_user

    locations = Map.new(Muni.places(user), &{&1.role, &1})

    assign(socket,
      locations: locations,
      plans: Enum.sort_by(Muni.boards_for_locations(user, locations), &(&1.label != "To work")),
      grants: Muni.grants(user)
    )
  end

  @impl true
  def handle_event("save-location", %{"role" => role, "place" => attrs}, socket)
      when role in ["home", "work"] and is_map(attrs) do
    case Muni.set_location(socket.assigns.current_user, role, attrs) do
      {:ok, _} ->
        {:noreply,
         socket
         |> reset_editor(role)
         |> put_flash(:info, String.capitalize(role) <> " saved.")}

      {:error, reason} ->
        {:noreply, update(socket, :errors, &Map.put(&1, role, message(reason)))}
    end
  end

  def handle_event("remove-location", %{"role" => role}, socket) when role in ["home", "work"] do
    :ok = Muni.remove_location(socket.assigns.current_user, role)

    {:noreply,
     reset_editor(socket, role) |> put_flash(:info, String.capitalize(role) <> " removed.")}
  end

  defp reset_editor(socket, role) do
    socket
    |> load()
    |> update(:versions, &Map.update(&1, role, 1, fn n -> n + 1 end))
    |> update(:errors, &Map.delete(&1, role))
  end

  defp message(:no_match),
    do: "Enter a more specific street address or choose a point on the map."

  defp message(:unavailable),
    do: "Address lookup is unavailable. Choose a point on the map or try again."

  defp message(_), do: "Enter a street address or choose a point on the map."

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active="muni">
      <.header>Muni</.header>
      <p class="meta">
        Set both locations to see your routes. Saving an address looks it up with the U.S. Census Geocoder.
      </p>
      <.location
        :for={role <- ["home", "work"]}
        role={role}
        place={@locations[role] || %Place{}}
        error={@errors[role]}
        version={Map.get(@versions, role, 0)}
      />
      <.panel :if={@plans != []} title="Your commute">
        <section :for={plan <- @plans} class="border-t border-seam pt-3">
          <h3 class="font-semibold">{plan.label}</h3>
          <p class="meta">
            {case length(plan.legs) do
              0 -> "No Metro route within walking range."
              1 -> "Direct Metro ride"
              _ -> "One transfer"
            end}
          </p>
          <ol>
            <li :for={{leg, index} <- Enum.with_index(plan.legs)} class="py-1">
              <span :if={index > 0}>Transfer to </span><strong>{leg["route"]} toward {leg[
                "direction"
              ]}</strong><br />
              {Catalog.stop(leg["route"], leg["code"])["stop"]} → {Catalog.stop(
                leg["route"],
                leg["alight"]
              )["stop"]}
            </li>
          </ol>
        </section>
      </.panel>
      <.panel :if={@plans != []} title="Device access">
        <a href={~p"/admin"}>Issue a device key</a>
        <div :for={{c, k} <- @grants} class="row">
          {k.label} · {c.label}
          <.form for={to_form(%{})} action={~p"/admin/muni/commutes/#{c.id}/grants/#{k.id}/delete"}>
            <.button variant="secondary">Remove access</.button>
          </.form>
        </div>
      </.panel>
    </Layouts.app>
    """
  end

  defp location(assigns) do
    ~H"""
    <.panel title={String.capitalize(@role)}>
      <div id={"#{@role}-editor-#{@version}"} phx-update="ignore">
        <.form
          for={to_form(%{})}
          id={"#{@role}-location-#{@version}"}
          phx-submit="save-location"
          action={~p"/admin/muni/locations"}
          class="stack py-4"
        >
          <input type="hidden" name="role" value={@role} />
          <input type="hidden" name="place[mode]" value={if @place.id, do: "pin", else: "address"} />
          <.input
            id={"#{@role}-address"}
            label={String.capitalize(@role)<>" address"}
            placeholder={
              if @place.id && is_nil(@place.street_address),
                do: "Location set by pin",
                else: "Street address"
            }
            name="place[street_address]"
            value={@place.street_address}
            maxlength="500"
          />
          <details id={"#{@role}-map-picker-#{@version}"} phx-hook="MuniMap" phx-update="ignore">
            <summary class="quiet">Choose on map</summary>
            <div
              data-map
              class="isolate mt-2 h-64 w-full overflow-hidden rounded-control border border-panel-edge"
              aria-label={String.capitalize(@role)<>" street map"}
            >
            </div>
            <p data-tile-status role="status" class="meta"></p>
            <details>
              <summary class="quiet">Coordinates</summary>
              <.input
                id={"#{@role}-latitude"}
                name="place[latitude]"
                label="Latitude"
                type="number"
                step="any"
                value={@place.latitude}
              />
              <.input
                id={"#{@role}-longitude"}
                name="place[longitude]"
                label="Longitude"
                type="number"
                step="any"
                value={@place.longitude}
              />
            </details>
          </details>
          <.button phx-disable-with="Saving…">Save {String.capitalize(@role)}</.button>
        </.form>
      </div>
      <details :if={@place.id}>
        <summary class="quiet">Remove {String.capitalize(@role)}</summary>
        <p class="meta">Removing this location also removes both boards and their device grants.</p>
        <.button type="button" variant="secondary" phx-click="remove-location" phx-value-role={@role}>Confirm removal</.button>
      </details>
      <p :if={@error} class="meta" role="alert">{@error}</p>
    </.panel>
    """
  end
end
