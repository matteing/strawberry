defmodule StrawberryWeb.MuniLive do
  use StrawberryWeb, :live_view
  alias Strawberry.Muni.Catalog

  alias Strawberry.Muni
  alias Strawberry.Muni.{Place, Commute}

  @impl true
  def handle_params(params, _, socket) do
    user = socket.assigns.current_user
    places = Muni.places(user)
    commutes = Muni.commutes(user)
    near = Enum.find(places, &(&1.id == params["near"]))

    {:noreply,
     assign(socket,
       places: places,
       commutes: commutes,
       grants: Muni.grants(user),
       near: near,
       stops: if(near, do: Catalog.nearby(near), else: Catalog.stops()),
       place: Enum.find(places, &(&1.id == params["place"])) || %Place{},
       commute: Enum.find(commutes, &(&1.id == params["commute"])) || %Commute{}
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active="muni">
      <.header>Muni</.header>
      <.panel title="Private places">
        <div :for={p <- @places} class="row">
          <a href={~p"/admin/muni?#{%{place: p.id}}"}>{p.label}</a>
          <.form for={to_form(%{})} action={~p"/admin/muni/places/#{p.id}/delete"}>
            <.button variant="secondary">Delete {p.label}</.button>
          </.form>
        </div>
        <.form for={to_form(%{})} action={~p"/admin/muni/places"} class="stack py-4">
          <input :if={@place.id} type="hidden" name="record_id" value={@place.id} />
          <.input
            name="place[label]"
            value={@place.label}
            label="Private name"
            required
            maxlength="80"
          />
          <.input
            id="muni-address"
            name="place[street_address]"
            value={@place.street_address}
            label="Street address (optional)"
            maxlength="500"
          />
          <div
            id="muni-picker"
            phx-hook="MuniMap"
            phx-update="ignore"
            data-search={~p"/admin/muni/address-search"}
            class="space-y-2"
          >
            <.button type="button" variant="secondary" data-search-address>Find address on map</.button>
            <p class="meta">
              Search sends the address to the U.S. Census Geocoder. You can also click the map or drag the pin.
            </p>
            <p data-search-status role="status" class="meta"></p>
            <div data-search-results class="space-y-1"></div>
            <div
              data-map
              class="isolate h-80 w-full overflow-hidden rounded-control border border-panel-edge"
              aria-label="Street map for selecting a private place"
            >
            </div>
            <p data-tile-status role="status" class="meta"></p>
          </div>
          <details>
            <summary class="quiet">Enter coordinates manually</summary>
            <.input
              id="muni-lat"
              type="number"
              step="any"
              name="place[latitude]"
              value={@place.latitude}
              label="Latitude"
              required
            />
            <.input
              id="muni-lon"
              type="number"
              step="any"
              name="place[longitude]"
              value={@place.longitude}
              label="Longitude"
              required
            />
          </details>
          <.button>{if @place.id, do: "Update place", else: "Add place"}</.button>
        </.form>
      </.panel>
      <.panel title="Commutes">
        <div :for={c <- @commutes} class="row">
          <a href={~p"/admin/muni?#{%{commute: c.id, near: c.origin_id}}"}>{c.label}</a>
          <.form for={to_form(%{})} action={~p"/admin/muni/commutes/#{c.id}/delete"}>
            <.button variant="secondary">Delete {c.label}</.button>
          </.form>
        </div>
        <p :if={@places == []}>Save a place to set up your first commute.</p>
        <div :if={@places != []} class="py-4">
          Show platforms nearest
          <a
            :for={p <- @places}
            class="quiet"
            href={~p"/admin/muni?#{%{near: p.id, commute: @commute.id}}"}
          >{p.label}</a>
        </div>
        <.form
          :if={@places != []}
          for={to_form(%{})}
          action={~p"/admin/muni/commutes"}
          class="stack py-4"
        >
          <input :if={@commute.id} type="hidden" name="record_id" value={@commute.id} />
          <.input
            name="commute[label]"
            value={@commute.label}
            label="Name shown on devices"
            required
            maxlength="80"
          />
          <.input
            type="select"
            name="commute[origin_id]"
            value={@commute.origin_id || (@near && @near.id)}
            label="From"
            options={Enum.map(@places, &{&1.label, &1.id})}
          />
          <.input
            type="select"
            name="commute[destination_id]"
            value={@commute.destination_id}
            label="To"
            options={Enum.map(@places, &{&1.label, &1.id})}
          />
          <p>
            Choose boarding platforms in travel order. Enter the destination shown on the train for each selected platform.
          </p>
          <div :for={i <- 0..5} class="row">
            <.input
              type="select"
              id={"platform-#{i}"}
              name="platform[]"
              label={"Leg #{i+1}"}
              value={platform(@commute.legs, i)}
              options={[
                {"Skip", ""}
                | Enum.map(
                    @stops,
                    &{&1["route"] <> " · " <> &1["stop"] <> " (" <> &1["code"] <> ")",
                     &1["route"] <> "/" <> &1["code"]}
                  )
              ]}
            />
            <.input
              id={"alight-#{i}"}
              name="alight[]"
              label="Transfer platform code (optional)"
              value={Enum.at(@commute.legs, i, %{})["alight"]}
              maxlength="10"
            />
            <.input
              id={"direction-#{i}"}
              name="direction[]"
              value={Enum.at(@commute.legs, i, %{})["direction"]}
              label="Toward"
              maxlength="80"
            />
          </div>
          <.input
            type="number"
            min="0"
            max="120"
            name="commute[buffer_minutes]"
            value={@commute.buffer_minutes}
            label="Transfer walking minutes (optional)"
          />
          <p>
            Boards show independent arrivals. A connection estimate requires a verified arrival at the transfer platform.
          </p>
          <.button>{if @commute.id, do: "Update commute", else: "Add commute"}</.button>
        </.form>
        <a :if={@commute.id || @place.id} href={~p"/admin/muni"}>Start a new entry</a>
      </.panel>
      <.panel title="Device access">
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

  defp platform(legs, index) do
    case Enum.at(legs, index) do
      nil -> ""
      leg -> leg["route"] <> "/" <> leg["code"]
    end
  end
end
