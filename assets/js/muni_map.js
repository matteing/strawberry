import L from "../vendor/leaflet/leaflet"

export const MuniMap = {
  mounted() {
    const picker = this.el
    const form = picker.closest("form")
    const address = form.querySelector("#muni-address")
    const lat = form.querySelector("#muni-lat")
    const lon = form.querySelector("#muni-lon")
    const status = picker.querySelector("[data-search-status]")
    const results = picker.querySelector("[data-search-results]")
    const button = picker.querySelector("[data-search-address]")
    const map = L.map(picker.querySelector("[data-map]"), {scrollWheelZoom: false})
    const lifecycle = new AbortController()
    const options = {signal: lifecycle.signal}
    let marker, request

    const pin = (point, zoom) => {
      lat.value = point.lat.toFixed(6)
      lon.value = point.lng.toFixed(6)
      if (!marker) {
        const icon = L.divIcon({className: "", html: '<div class="muni-map-pin"></div>', iconSize: [20, 20], iconAnchor: [10, 24]})
        marker = L.marker(point, {icon, draggable: true, title: "Selected place"}).addTo(map)
        marker.on("dragend", () => pin(marker.getLatLng().wrap()))
      } else {
        marker.setLatLng(point)
      }
      if (zoom) map.setView(point, zoom)
    }
    const validCoordinates = () => lat.value !== "" && lon.value !== "" &&
      Math.abs(lat.valueAsNumber) <= 90 && Math.abs(lon.valueAsNumber) <= 180
    const manualPin = () => {
      if (validCoordinates()) pin(L.latLng(lat.valueAsNumber, lon.valueAsNumber), 16)
    }
    map.setView([37.765, -122.438], 12)
    manualPin()
    const tileStatus = picker.querySelector("[data-tile-status]")
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: 19, referrerPolicy: "origin", attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>'
    }).on("tileerror", () => { tileStatus.textContent = "Some streets could not load. You can still search or enter coordinates." })
      .on("tileload", () => { tileStatus.textContent = "" }).addTo(map)
    map.on("click", event => pin(event.latlng.wrap()))
    for (const input of [lat, lon]) {
      input.addEventListener("change", manualPin, options)
      input.addEventListener("invalid", () => { input.closest("details").open = true }, options)
    }
    const resetSearch = () => {
      request?.abort()
      results.replaceChildren()
      status.textContent = ""
      button.disabled = false
    }
    const search = async () => {
      resetSearch()
      const query = address.value.trim()
      if (!query) { status.textContent = "Enter a house number and street, or click the map."; address.focus(); return }
      request = new AbortController()
      const signal = request.signal
      button.disabled = true
      status.textContent = "Looking up address…"
      const choose = match => {
        pin(L.latLng(match.latitude, match.longitude), 17)
        results.replaceChildren()
        status.textContent = match.label
      }
      try {
        const response = await fetch(picker.dataset.search, {
          method: "POST", headers: {"content-type": "application/json", "x-csrf-token": document.querySelector("meta[name='csrf-token']").content},
          body: JSON.stringify({street_address: query.includes(",") ? query : query + ", San Francisco, CA"}), signal
        })
        if (!response.ok) throw new Error()
        const {matches} = await response.json()
        if (signal.aborted) return
        if (matches.length === 1) choose(matches[0])
        else {
          status.textContent = matches.length ? "Choose an address." : "No match. Try the house number, street and city, or click the map."
          for (const match of matches) {
            const choice = document.createElement("button")
            choice.type = "button"
            choice.className = "quiet block"
            choice.textContent = match.label
            choice.addEventListener("click", () => choose(match), {once: true})
            results.append(choice)
          }
        }
      } catch {
        if (!signal.aborted) status.textContent = "Address search is unavailable. Drop a pin or enter coordinates."
      } finally {
        if (!signal.aborted) button.disabled = false
      }
    }
    address.addEventListener("input", resetSearch, options)
    address.addEventListener("keydown", event => {
      if (event.key === "Enter") { event.preventDefault(); search() }
    }, options)
    button.addEventListener("click", search, options)
    const size = new ResizeObserver(() => map.invalidateSize())
    size.observe(map.getContainer())
    this.cleanup = () => { lifecycle.abort(); request?.abort(); size.disconnect(); map.remove() }
  },
  destroyed() { this.cleanup() }
}
