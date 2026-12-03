<p align="center"><img src="docs/strawberry.svg" alt="strawberry" width="260"></p>

My home for smol apps, IoT APIs and experiments.

- **Metrics** lets each JamOS user register machines, issue machine-bound keys in Keychain, and follow their live system readings.
- **📬 Mailbox** lets two BUSY Bars send messages to each other.
- **🎵 Music** tracks what I’m listening to on my personal Apple Music account and keeps my listening history.
- **⛏️ Minecraft** uses a small Paper plugin to report how many players are online and how fast my server is ticking. I can follow along through the API or the backoffice.
- **🚋 Muni** follows the trains on my commute. I set Home and Work in the backoffice, and Strawberry plans the Metro stops and transfers in both directions.

## Why I built it

I kept needing small, authenticated APIs for personal projects. My BUSY Bar needs to reach its mailbox when I’m away from home, and collecting my Apple Music history takes a scheduled job and somewhere to keep the results. I wanted one place to run those apps around the clock, reachable from outside my home server’s VPN.

Strawberry gives them a Postgres database and a backoffice where I can manage messages, connections, and device keys. Realtime events are the fun part. When one BUSY Bar sends a message, the other can light up as soon as it arrives.

## Stack

- **Elixir and Phoenix** serve the HTTP API and device connections. The React backoffice runs at [my.matteing.com](https://my.matteing.com). Phoenix Channels give each mailbox a private WebSocket channel for new messages and read receipts.
- **PostgreSQL and Ecto** keep the state I care about, from the first time a message was read to the tracks I played last week. Each app owns its tables and migrations.
- **Oban** uses that same database for background jobs. Apple Music polls can retry after an outage, and a mailbox notification can be queued in the same transaction that saves the message.
- **mise** gives me one set of commands for the Phoenix app under `apps/server/` and the Java plugin under `integrations/minecraft/paper/`. Mix builds the app, and the Gradle wrapper builds the plugin JAR.

When I add an app, I give it routes, a backoffice screen, and a set of permissions for device keys. It shares the existing login and navigation. [Adding an app](docs/guide.md#add-an-app)

## Getting Started

Install mise and start PostgreSQL, then run these from the repo root.

```sh
mise install
mise run setup
mise run server:dev
```

[Create the two accounts](docs/guide.md#run-locally), run `mise run client:dev`, and sign in to [JamOS](http://localhost:5174).

For a first API call, create a Mailbox key with read access and try `GET /v1/mailbox/phrases`. The [Hurl examples](apps/server/test/http) show the requests, and the [OpenAPI spec](openapi.json) describes the responses.

Run `mise run build` to build the Phoenix image, browser client, UI gallery, and Paper JAR. Each has its own target: `server:build`, `client:build`, `ui:build`, and `paper:build`. Use `client:image` to package the browser client into its release image. The image builds use Docker. Run `mise run check` for the shared checks.

[Connect a Minecraft server](integrations/minecraft/paper/README.md)

## JamOS interface kit

Run `mise run ui:install` and `mise run ui:gallery` from the root to open the React gallery with local sample data. The gallery uses the same package entry point as JamOS apps. [Illustrated interface guidelines](docs/hig/README.md)

## Why Strawberry?

Idk, it's a tasty fruit. It's wholesome.

## License

[MIT](LICENSE). Bundled fonts follow their own terms. [Young Serif](apps/server/priv/static/fonts/YoungSerif-LICENSE.txt) · [Sergio Hand](apps/server/priv/static/fonts/SergioHand-NOTICE.txt).

### JamOS

Run `mise run ui:install` once. Use `mise run ui:gallery` to live-edit the
shared kit with React Fast Refresh. Run `mise run ui:build` to generate the
standalone gallery in `apps/client/gallery/dist`.

For the connected desktop, start Phoenix with `mise run server:dev` and launch
`mise run client:dev` in another terminal. Open `http://localhost:5174`.
Vite proxies browser API calls to the local Phoenix server on port 4000.
`mise run client:build` produces the production SPA in `apps/client/dist`.

JamOS runs at `my.matteing.com` and uses the existing Phoenix cookie at
`jam.matteing.com`. Each browser mailbox stream uses that session and
subscribes to its owner's events. Opening or reconnecting the stream
refreshes the current folder and message.

The Phoenix release uses `fly.server.toml`. The **Release JamOS** workflow
deploys main independently using
`fly.client.toml`. Provision the `matteing-jamos` Fly app, attach
`my.matteing.com`, and store an app-scoped deploy token as
`JAMOS_FLY_API_TOKEN` in the `jamos-production` GitHub environment before
the first release. Deploy the Phoenix browser API before releasing the SPA.
