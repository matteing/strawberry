import {prepareMusicConnection} from "./music_connection"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

const csrfToken = document.querySelector("meta[name='csrf-token']").content
const liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}})
liveSocket.connect()

prepareMusicConnection(csrfToken)

document.addEventListener("click", async event => {
  if (!event.target.closest?.("[data-copy-key]")) return
  const status = document.querySelector("[data-copy-status]")
  try {
    await navigator.clipboard.writeText(document.querySelector("#new-api-key").textContent.trim())
    status.textContent = "Key copied."
  } catch {
    status.textContent = "Select the key above and copy it manually."
  }
})

// Discard an estimate when its server-supplied freshness window ends.
const playback = document.querySelector("[data-playback-expires]")
if (playback) {
  const expires = Date.parse(playback.dataset.playbackExpires)
  const start = Date.parse(playback.dataset.playbackStart)
  const position = playback.querySelector("[data-position]")
  const update = () => {
    const now = Date.now()
    playback.hidden = now >= expires
    if (playback.hidden) return
    const seconds = Math.max(0, Math.floor((now - start) / 1000))
    position.textContent = Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
  }
  update()
  const timer = window.setInterval(() => {
    update()
    if (playback.hidden) window.clearInterval(timer)
  }, 1000)
  window.addEventListener("pageshow", update)
}

document.addEventListener("click", event => {
  const map = event.target.closest?.("#muni-map")
  if (!map) return
  const point = new DOMPoint(event.clientX, event.clientY).matrixTransform(map.getScreenCTM().inverse())
  document.querySelector("#muni-lat").value = (37.82 - point.y / 3333.33).toFixed(6)
  document.querySelector("#muni-lon").value = (point.x / 3750 - 122.53).toFixed(6)
  const pin = document.querySelector("#muni-pin")
  pin.setAttribute("cx", point.x)
  pin.setAttribute("cy", point.y)
})
