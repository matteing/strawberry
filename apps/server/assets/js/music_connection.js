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
    let attempt
    let music
    let pendingGrant = null
    const connectLabel = connect.textContent

    async function prepareAttempt() {
      const startedAt = performance.now()
      const fresh = await post(panel.dataset.begin, {})
      if (!Number.isFinite(fresh.expires_in) || fresh.expires_in <= 0) {
        throw new ConnectionError("Strawberry did not return a usable authorization attempt.")
      }
      if (!pendingGrant) {
        await MusicKit.configure({
          developerToken: fresh.developer_token,
          app: { name: "Strawberry", build: "0.3.0" }
        })
        music = MusicKit.getInstance()
      }
      attempt = { nonce: fresh.nonce, expiresAt: startedAt + fresh.expires_in * 1000 }
    }

    await prepareAttempt()

    connect.onclick = async () => {
      connect.disabled = true
      reset.disabled = true

      try {
        if (!attempt || performance.now() >= attempt.expiresAt) {
          status.textContent = "Preparing Apple Music authorization…"
          await prepareAttempt()
          if (!pendingGrant) {
            status.textContent = "Apple Music is ready. Select Connect Apple Music to continue."
            return
          }
        }

        if (!pendingGrant) {
          status.textContent = "Waiting for Apple Music authorization…"
          // Call before awaiting anything on this click so MusicKit can open its popup.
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
        if (error.status === 409) attempt = null
        if ([403, 422].includes(error.status)) {
          pendingGrant = null
          attempt = null
        }
        status.textContent = authorizationFailure(error)
      } finally {
        connect.textContent = pendingGrant ? "Retry verification" : connectLabel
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
        attempt = null
        connect.textContent = connectLabel
        status.textContent = "Apple sign-in cleared. Select Connect Apple Music to prepare a new sign-in."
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
