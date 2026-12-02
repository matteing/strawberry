defmodule StrawberryWeb.MuniLive do
  use StrawberryWeb, :live_view
  alias Strawberry.Muni.Catalog

  alias Strawberry.Muni
  alias Strawberry.Muni.Place

  @impl true
  def handle_params(params, _, socket) do
    user = socket.assigns.current_user
    places = Muni.places(user)
    commutes = Muni.commutes(user)
    existing = Enum.find(commutes, &(&1.label == "To work"))
    home = existing && existing.origin_id
    work = existing && existing.destination_id

    {:noreply,
     assign(socket,
       places: places,
       grants: Muni.grants(user),
       home: home,
       work: work,
       configured: existing != nil,
       plans: commutes |> Enum.sort_by(&(&1.label != "To work")),
       issue: nil,
       place: Enum.find(places, &(&1.id == params["place"])) || %Place{}
     )}
  end

  @impl true
  def handle_event("suggest", %{"home_id" => home, "work_id" => work}, socket) do
    {plans, issue} =
      case Muni.suggest(socket.assigns.current_user, home, work) do
        {:ok, plans} ->
          {plans, nil}

        {:error, :no_route} ->
          {[],
           "No Metro route found in both directions with up to one transfer and a 1 km walk at either end."}

        _ ->
          {[], if(home != "" and work != "", do: "Choose two different places.")}
      end

    {:noreply, assign(socket, home: home, work: work, plans: plans, issue: issue)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app current_user={@current_user} flash={@flash} active="muni">
      <.header>Muni</.header>
      <.panel title="Home and Work">
        <p :if={length(@places) < 2} class="py-4">
          Save two places below to plan your trip to work and back home.
        </p>
        <.form
          :if={length(@places) >= 2}
          for={to_form(%{})}
          action={~p"/admin/muni/commutes"}
          phx-change="suggest"
          id="commute-setup"
          class="stack py-4"
        >
          <.input
            type="select"
            name="home_id"
            label="Home"
            value={@home}
            options={[{"Choose home", ""} | Enum.map(@places, &{&1.label, &1.id})]}
            required
          />
          <.input
            type="select"
            name="work_id"
            label="Work"
            value={@work}
            options={[{"Choose work", ""} | Enum.map(@places, &{&1.label, &1.id})]}
            required
          />
          <p :if={@issue} role="status">{@issue}</p>
          <section :for={plan <- @plans} class="border-t border-seam pt-3">
            <h3 class="font-semibold">{plan.label}</h3>
            <p class="meta">
              {if length(plan.legs) == 1, do: "Direct Metro ride", else: "One transfer"}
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
          <.button disabled={@plans == []}>Save both directions</.button>
        </.form>
        <details :if={@configured}>
          <summary class="quiet">Clear commute setup</summary>
          <.form for={to_form(%{})} action={~p"/admin/muni/commutes/clear"} class="stack py-4">
            <p>This removes both boards and their device grants. Your saved places stay available.</p>
            <.button variant="secondary">Clear both directions</.button>
          </.form>
        </details>
      </.panel>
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
end
