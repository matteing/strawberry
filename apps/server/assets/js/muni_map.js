import L from "../vendor/leaflet/leaflet"

export const MuniMap = {
  mounted() {
    const picker = this.el
    const form = picker.closest("form")
    const field = name => form.elements.namedItem("place[" + name + "]")
    const address = field("street_address")
    const lat = field("latitude")
    const lon = field("longitude")
    const mode = field("mode")
    const controls = new AbortController()
    const options = {signal: controls.signal}
    let map, marker

    const setPin = point => {
      if (marker) marker.setLatLng(point)
      else {
        const icon = L.divIcon({className: "", html: '<div class="muni-map-pin"></div>', iconSize: [20, 20], iconAnchor: [10, 24]})
        marker = L.marker(point, {icon, draggable: true, title: "Selected location"}).addTo(map)
        marker.on("dragend", () => choose(marker.getLatLng().wrap()))
      }
    }
    const choose = point => {
      lat.value = point.lat.toFixed(6)
      lon.value = point.lng.toFixed(6)
      mode.value = "pin"
      address.value = ""
      setPin(point)
    }
    const coordinates = () => Number.isFinite(lat.valueAsNumber) && Math.abs(lat.valueAsNumber) <= 90 &&
      Number.isFinite(lon.valueAsNumber) && Math.abs(lon.valueAsNumber) <= 180
    const openMap = () => {
      if (!picker.open) return
      if (map) { map.invalidateSize(); return }
      map = L.map(picker.querySelector("[data-map]"), {scrollWheelZoom: false}).setView([37.765, -122.438], 12)
      if (coordinates()) {
        const point = L.latLng(lat.valueAsNumber, lon.valueAsNumber)
        setPin(point)
        map.setView(point, 16)
      }
      const status = picker.querySelector("[data-tile-status]")
      L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
        maxZoom: 19, referrerPolicy: "origin", attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>'
      }).on("tileerror", () => { status.textContent = "Some streets could not load. You can still enter an address or coordinates." })
        .on("tileload", () => { status.textContent = "" }).addTo(map)
      map.on("click", event => choose(event.latlng.wrap()))
    }
    picker.addEventListener("toggle", openMap, options)
    address.addEventListener("input", () => { mode.value = "address" }, options)
    for (const input of [lat, lon]) {
      input.addEventListener("change", () => {
        mode.value = "pin"
        if (map && coordinates()) {
          const point = L.latLng(lat.valueAsNumber, lon.valueAsNumber)
          choose(point)
          map.setView(point, 16)
        }
      }, options)
    }
    openMap()
    this.cleanup = () => { controls.abort(); map?.remove() }
  },
  destroyed() { this.cleanup() }
}
