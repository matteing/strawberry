import {MuniMap} from "./muni_map"
import {prepareMusicConnection} from "./music_connection"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

const csrfToken = document.querySelector("meta[name='csrf-token']").content
const liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}, hooks: {MuniMap}})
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
