import assert from "node:assert/strict"
import test from "node:test"
import { prepareMusicConnection } from "../../assets/js/music_connection.js"

async function setup(t, completionStatuses) {
  const connect = { textContent: "Connect Apple Music" }
  const reset = {}
  const status = {}
  const controls = { "[data-connect]": connect, "[data-reset]": reset, "[data-status]": status }
  const panel = {
    dataset: { begin: "/begin", complete: "/complete" },
    querySelector: (selector) => controls[selector]
  }
  const calls = []
  let now = 0
  let attemptNumber = 0

  t.mock.method(performance, "now", () => now)
  t.mock.method(globalThis, "fetch", async (url, options) => {
    if (url === "/begin") {
      attemptNumber++
      calls.push(["begin", attemptNumber])
      return Response.json({ nonce: String(attemptNumber), developer_token: "developer", expires_in: 300 })
    }
    calls.push(["complete", JSON.parse(options.body)])
    const status = completionStatuses.shift()
    return Response.json(status === 409 ? { error: "Replaced" } : {}, { status })
  })
  globalThis.document = { querySelector: () => panel }
  globalThis.window = {
    MusicKit: {
      configure: async () => { calls.push(["configure"]) },
      getInstance: () => ({
        authorize: async () => {
          calls.push(["authorize"])
          return "apple-grant"
        }
      })
    },
    location: { reload: () => { calls.push(["reload"]) } }
  }
  t.after(() => {
    delete globalThis.document
    delete globalThis.window
  })

  await prepareMusicConnection("csrf")
  return { connect, status, calls, advance: (ms) => { now += ms } }
}

test("an expired attempt is prepared on one click and opens Apple on the next click", async (t) => {
  const { connect, status, calls, advance } = await setup(t, [200])
  advance(301_000)

  await connect.onclick()
  assert.deepEqual(calls, [["begin", 1], ["configure"], ["begin", 2], ["configure"]])
  assert.match(status.textContent, /continue/)

  const completion = connect.onclick()
  assert.deepEqual(calls.at(-1), ["authorize"])
  await completion
  assert.deepEqual(calls.slice(-2), [
    ["complete", { nonce: "2", music_user_token: "apple-grant" }],
    ["reload"]
  ])
})

test("a superseded attempt can retry verification with a fresh nonce and the existing grant", async (t) => {
  const { connect, calls } = await setup(t, [409, 200])

  await connect.onclick()
  assert.equal(connect.textContent, "Retry verification")

  await connect.onclick()
  assert.deepEqual(calls.slice(2), [
    ["authorize"],
    ["complete", { nonce: "1", music_user_token: "apple-grant" }],
    ["begin", 2],
    ["complete", { nonce: "2", music_user_token: "apple-grant" }],
    ["reload"]
  ])
})
