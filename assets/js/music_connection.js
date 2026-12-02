class ConnectionError extends Error {
  constructor(message, status) {
    super(message)
    this.status = status
  }
}

function authorizationFailure(error) {
  if (error instanceof ConnectionError) return error.message

  if (error === "Storefront Country Code error." || error?.message === "Storefront Country Code error.") {
    return "Apple Music could not verify your account’s storefront after consent. Strawberry did not receive a grant."
  }

  const code = [error?.name, error?.code, error?.errorCode, error].find(
    value => typeof value === "string" && /^[A-Z][A-Z_]{2,39}_ERROR$/.test(value)
  )
  if (code === "AUTHORIZATION_ERROR") {
    return "Apple Music did not issue an authorization token (AUTHORIZATION_ERROR)."
  }

  if (error?.name === "NotAllowedError") {
    return "The browser blocked Apple Music authorization (NotAllowedError)."
  }
  const detail = code ? ` (${code})` : ""
  return `Apple Music authorization did not finish${detail}.`
}

function loadMusicKit() {
  if (window.MusicKit) return Promise.resolve(window.MusicKit)

  return new Promise((resolve, reject) => {
    const script = document.createElement("script")
    const onReady = () => {
      clearTimeout(timeout)
      resolve(window.MusicKit)
    }
    const onError = () => {
      clearTimeout(timeout)
      document.removeEventListener("musickitloaded", onReady)
      reject(new ConnectionError("Apple Music could not load. Reload to try again."))
    }
    const timeout = setTimeout(onError, 15_000)

    document.addEventListener("musickitloaded", onReady, { once: true })
    script.addEventListener("error", onError, { once: true })
    script.src = "https://js-cdn.music.apple.com/musickit/v3/musickit.js"
    script.async = true
    document.head.append(script)
  })
}

export async function prepareMusicConnection(csrfToken) {
  const panel = document.querySelector("#music-authorization")
  if (!panel) return

  const connect = panel.querySelector("[data-connect]")
  const reset = panel.querySelector("[data-reset]")
  const status = panel.querySelector("[data-status]")

  async function post(path, body) {
    const response = await fetch(path, {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", "X-CSRF-Token": csrfToken },
      body: JSON.stringify(body)
    })

    const result = await response.json().catch(() => ({}))
    if (!response.ok) throw new ConnectionError(result.error || "Apple Music setup failed. Reload to try again.", response.status)
    return result
  }

  try {
    const MusicKit = await loadMusicKit()
    const attempt = await post(panel.dataset.begin, {})
    await MusicKit.configure({
      developerToken: attempt.developer_token,
      app: { name: "Strawberry", build: "0.3.0" }
    })
    const music = MusicKit.getInstance()
    const connectLabel = connect.textContent
    let pendingGrant = null

    connect.onclick = async () => {
      connect.disabled = true
      reset.disabled = true
      status.textContent = "Waiting for Apple Music authorization…"

      try {
        if (!pendingGrant) {
          const token = await music.authorize()
          if (typeof token !== "string" || !token.trim()) {
            throw new ConnectionError("Apple Music finished without returning a user token.")
          }
          pendingGrant = token.trim()
        }
        status.textContent = "Verifying the connection…"
        await post(panel.dataset.complete, {
          nonce: attempt.nonce,
          music_user_token: pendingGrant
        })
        window.location.reload()
      } catch (error) {
        if ([403, 409, 422].includes(error.status)) pendingGrant = null
        connect.textContent = pendingGrant ? "Retry verification" : connectLabel
        status.textContent = authorizationFailure(error)
        connect.disabled = false
        reset.disabled = false
      }
    }

    reset.onclick = async () => {
      if (!window.confirm("Clear the Apple Music grant? Polling resumes after you connect again.")) return
      connect.disabled = true
      reset.disabled = true
      try {
        await music.unauthorize()
        pendingGrant = null
        connect.textContent = connectLabel
        status.textContent = "Apple sign-in cleared. Select Connect Apple Music to sign in again."
      } catch {
        status.textContent = "Could not clear Apple sign-in. Try again."
      } finally {
        connect.disabled = false
        reset.disabled = false
      }
    }

    connect.disabled = false
    reset.disabled = false
    status.textContent = ""
  } catch (error) {
    status.textContent = error instanceof ConnectionError
      ? error.message : "Apple Music setup failed. Reload to try again."
  }
}
