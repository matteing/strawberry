# Strawberry guide

## Run locally

Run Mix and Hurl commands in this guide from `apps/server/`. Run mise and Fly commands from the repository root.

Use Elixir 1.18, Erlang/OTP 28, and PostgreSQL. Local development and tests default to PostgreSQL at `127.0.0.1:5432` with user and password `postgres`. Override with `STRAWBERRY_PGHOST`, `STRAWBERRY_PGPORT`, `STRAWBERRY_PGUSER`, and `STRAWBERRY_PGPASSWORD`.

```sh
mix setup
mix phx.server
```

Bootstrap the two accounts from a trusted shell. The setup command reads `STRAWBERRY_ADMIN_USERNAME`, `STRAWBERRY_ADMIN_PASSWORD`, `STRAWBERRY_USER_USERNAME`, and `STRAWBERRY_USER_PASSWORD` from the environment. Use distinct usernames and passwords of at least 12 characters and at most 72 bytes. Load the initial passwords privately before running the command.

```sh
mix run --no-start -e 'Strawberry.Release.bootstrap()'
```

Run `mise run client:dev` at the repository root and open `http://localhost:5174/keys` to sign in and create a key. Copy the secret when it appears. Strawberry stores only a digest and records creation and revocation as audit events. The regular user has access to Mailbox and their own keys. The superuser can also issue Music keys and the Music website credential.

## Run the HTTP examples

Install [Hurl](https://hurl.dev/docs/installation.html) and start Strawberry with `mix phx.server`. With the two local accounts bootstrapped, create three Mailbox keys in the backoffice:

| Name in Hurl | Owner | Access |
| --- | --- | --- |
| `mailbox_sender_key` | Sender | `mailbox:read`, `mailbox:write` |
| `mailbox_write_key` | Same sender | `mailbox:write` |
| `mailbox_recipient_key` | Other account | `mailbox:read`, `mailbox:write` |

Pass the values through the respective `HURL_SECRET_` environment variables, such as `HURL_SECRET_mailbox_sender_key`. Alternatively, put the three names and values in a private `.env.hurl` file using one `name=value` per line. Git ignores that filename. In either case, use keys issued for the local database.

```sh
hurl --test --variable base_url=http://localhost:4000 test/http/access.hurl test/http/mailbox-delivery.hurl test/http/music-access.hurl
```

For the file option, add `--secrets-file .env.hurl`. The delivery example chooses the other enabled account and an active phrase, sends a fresh local message, and records display. Use the two-account local database so recipient discovery matches the key you supply. Run individual files by name when you only need one scenario.

The Minecraft report example uses a disposable server, its `server_id`, `minecraft_writer_key`, and `minecraft_reader_key`. Pass a fresh numeric `generation` greater than the previous run.

Discover the current key’s REST operations with `GET /v1/apps/{app}/capabilities`. The response includes the server binding for Minecraft reader and writer keys. Send JSON writes with `Content-Type: application/json`.

Use [OpenAPI](../openapi.json) to look up schemas and status codes. Add an executable example in [test/http](../apps/server/test/http) alongside each new API flow.

## Use Mailbox

The backoffice has **Inbox** and **Sent** tabs. Both users manage their device keys under **Keychain**. The superuser manages the shared phrase catalog under **Mailbox → Phrases**. Editing or retiring a phrase preserves the wording of messages already sent.

A device uses `GET /v1/mailbox/recipients` and `GET /v1/mailbox/phrases` to fill its pickers. Use a new `client_message_id` for each new send and reuse it on retry. Listing the inbox leaves the message unread. Send `PUT /v1/mailbox/messages/{id}/read` after the full phrase appears. Retries return the same `read_at`.

Run one Strawberry server per local database so Oban workers and WebSocket connections share the same PubSub node. For realtime updates, connect with Phoenix’s `Socket` and `authToken`. The recipients response includes `self_id`.

```javascript
import { Socket } from "phoenix"

const socket = new Socket("/socket", { authToken: strawberryKey })
const mailbox = socket.channel(`mailbox:${selfId}`)
mailbox.on("message_sent", refreshMailbox)
mailbox.on("message_read", refreshMailbox)
socket.connect()
mailbox.join().receive("ok", refreshMailbox)
```

Each event contains a `message_id`. Fetch `GET /v1/mailbox/messages/{id}` to refresh that message. Both participants can retrieve it with read scope. The creation response carries the same member URL in `Location`. Serialize refreshes, and run another refresh if an event arrives while the current fetch is in progress. Fetch again after joining on reconnect. This covers missed or duplicate events and keeps fetching separate from display acknowledgment. Only the account owner’s read-capable key can join its topic. Revoking the key disconnects its active sockets.

## API key scopes

In **Keychain → New key**, select individual scopes across any apps available to your account. For example, a device with `mailbox:write` and `music:public:read` can send a message and display public playback. It needs `mailbox:read` to discover recipients or phrases. The same bearer key works for both apps. Use each app’s capabilities endpoint to discover its effective operations.

For `minecraft:read` or `minecraft:write`, select one server you own. The separate `minecraft:list` scope grants access to the owner’s directory. Each server supports one active publisher. Revocation applies to the entire key, including its other app grants. The server’s Rotate writer action replaces the old credential and preserves its granted scopes.

`Accounts.create_key(user, %{label: "Desk", lifetime: "90", scopes: ["mailbox:write", "music:public:read"]})` returns `{:ok, {key, plaintext}}`. Supply `server_id` for bound scopes. The issuer validates the entire selection before inserting the key and creation event in one transaction. Effective scopes are intersected with the owner’s current grants at authentication and socket rechecks. Audit entries reference the owner and the key record containing its granted scopes and binding.

## Add an app

Register its ID, scopes, eligible roles and policy module in `Strawberry.Apps`. Its policy implements `Bodyguard.Policy.authorize/3` and lists discoverable REST operations in `Strawberry.Access.operations/0`. Call `Strawberry.Access.allowed?(actor, app_id, action, target)` at the operation boundary. Pass the requested resource for bound operations. Keep row ownership restrictions in the database query. Capability discovery runs the same policy against the key’s binding. Named presets are compatibility aliases for older issuance callers.

## Connect Apple Music

Each Strawberry superuser can connect one Apple Music account. Their signing key, Apple grant, polling state, library metadata and listening history belong to that owner. Music REST requests and socket tickets use the Strawberry device key’s owner. Configure `MUSIC_ENCRYPTION_KEYS` as a server secret before connecting an account. The value is a JSON object mapping key versions to Base64-encoded 32-byte keys. Generate the initial value privately:

```sh
printf '{"1":"%s"}\n' "$(openssl rand -base64 32)"
```

Upgrading from the single-account schema discards the previous connection, cached tracks and listening archive. Each owner must add their signing key and authorize Apple Music after migration.

Keep the keyring with your backup credentials. The highest version encrypts new values. Keep older versions available while any stored credential or backup still uses them.

1. Sign in as the Strawberry superuser who will own this connection. Open **Music → Connection… → Add signing key…**.
2. Enter the Apple Developer Team ID and Key ID, upload the MusicKit `.p8` file, and confirm your Strawberry password. Strawberry checks the key with Apple before activating it.
3. On **Music → Connection**, choose **Connect Apple Music** and complete Apple’s consent flow. Use the account whose listening history you want to publish. A successful connection schedules the first Oban poll.
4. If Apple revokes the grant, return to this screen and choose **Reconnect…**. Use **Clear browser sign-in…** if MusicKit keeps returning a rejected grant. Replace the `.p8` separately if Apple rejects the signing key.

Use **Music → Connection…** in JamOS for browser authorization. The developer token is bound to the configured JamOS origin. Keep a single Strawberry process group running the poll queue and Oban cron. `MUSIC_POLL_INTERVAL_SECONDS` defaults to 15 and accepts 1 to 30 seconds.

The Music screen shows poll health, the estimated current track while fresh, and the paginated History tab. PostgreSQL keeps all observed listens. Postgres preserves the last observation and active estimate across short restarts. A change of track between fresh polls starts a new listen. Strawberry estimates its start at the previous track’s predicted end when that falls between observations, or halfway between observations for a skip. The first poll after a new connection or a gap of 45 seconds establishes a fresh baseline. Apple’s history can miss pauses, seeks, and immediate repeats. The Music backoffice reads these snapshots and observed listens directly.

## Release options

Supply `DATABASE_URL` and `SECRET_KEY_BASE` securely. Set `PHX_HOST` to your hostname, `PORT` to the internal HTTP port, and `PHX_SERVER=true` on the web process. Production trusts `X-Forwarded-Proto` for HTTPS detection. The ingress must overwrite that header, and only trusted proxies should be able to reach the origin listener.

Use `Strawberry.Accounts.change_role/2` and `disable_user/1` for access changes. Both invalidate browser sessions and disconnect device transports. Demotion or disablement stops Music polling and clears the stored Apple user grant. A returning operator must authorize Apple Music again. JamOS sends login and Music credentials in the request body. Credential fields in the query string receive HTTP 400.

Rate limits are per Strawberry node. On Fly, the IPv4-only HTTP listener uses Fly Proxy’s overwritten Fly-Client-IP header for login, REST and WebSocket handshake limits. Keep the listener behind Fly Proxy when enabling STRAWBERRY_FLY_PROXY. Other deployments use the network peer. Username and API-key limits apply separately.

Before treating these as per-client limits, verify the deployed proxy chain and origin access controls, confirm how ingress handles client-supplied forwarding headers, and record the peer addresses Strawberry sees from two distinct clients over REST and both WebSocket paths. Any future client IP handling needs an explicit trusted proxy boundary and consistent identity for HTTP and WebSocket limits.

```sh
MIX_ENV=prod mix phx.digest
MIX_ENV=prod mix release
_build/prod/rel/strawberry/bin/strawberry eval 'Strawberry.Release.migrate()'
_build/prod/rel/strawberry/bin/strawberry eval 'Strawberry.Release.bootstrap()'
```

Run bootstrap once with the initial username and password variables present. Remove them from the bootstrap process environment afterward. Start the release after migration.

## Verify

```sh
mix precommit
```

The checks cover formatting, compilation warnings, and integration tests against PostgreSQL. Keep authorization and transaction boundaries visible in review, and extract helpers when they clarify the decision they own.

## Publish listening activity

Create a **music:public:read** key for the matteing.com server. The website keeps this bearer key in its server environment. Give an owner client a separate `music:read` key to page through the archive.

Current playback, recent tracks, artwork, and browser tickets accept either `music:public:read` or `music:read`. The listening archive requires `music:read`. The public channel checks the parent key’s effective scopes when a client joins and at periodic access checks.

| Endpoint | Result |
| --- | --- |
| `GET /v1/music/snapshot` | Both socket projections from one observation. Use this for initial load and HTTP resynchronization. |
| `GET /v1/music/current` | A nullable estimate with the track, start time, and expiry. Use `server_time` and locally elapsed time for progress. |
| `GET /v1/music/recent` | Up to 30 tracks in Apple’s order. After 30 seconds the snapshot is stale. At five minutes it returns an empty list and `unavailable: true`. |
| `GET /v1/music/history` | Observed track transitions, newest first. Pass `next_cursor` as `cursor` for older listens. The owner can also open **Music → View listening history**. |
| `POST /v1/music/socket-token` | A two-minute ticket for the `music:public` topic. Revoking the parent key disconnects active clients. |

Set `MUSIC_WEBSITE_ORIGIN` to the website’s exact origin (default `https://matteing.com`). The website server requests a ticket and passes it to the browser. Use the Phoenix client’s `authToken` option when connecting to `/music-socket`. The join reply and each `snapshot` event contain both `current` and `recent`. Prefer the highest revision, then the latest server time. Renew the ticket before expiry, resynchronize on every join, and honor the playback deadline even while offline.

Run the music examples with a private `.env.hurl` secrets file containing `music_website_key`, and `music_owner_key`:

```sh
hurl --test --variable base_url=http://localhost:4000 --secrets-file .env.hurl test/http/music-feed.hurl
```

### Animated album artwork

`GET /v1/music/artwork?albumId=1499378108` returns `standard` and `hq` MP4 URLs for the US Apple Music storefront. Pass a catalog `songId` when a library track has no catalog album ID. The Music website and read scopes can both access this endpoint. The response includes Apple’s `dominantColor` as a hex color when available. Static albums return null clip URLs. If motion lookup fails, Strawberry returns any available clip or color with `retryable: true`. A complete upstream failure returns 503.

Set `HURL_SECRET_music_website_key` to a local Music website key to exercise both lookups against Apple.

```sh
hurl --test --variable base_url=http://localhost:4000 test/http/live/music-artwork.hurl
```

## Fly deployment

The production app runs one always-on shared Machine in Ashburn. Phoenix and Oban share the process. Managed Postgres uses Fly’s private IPv6 network. The release command runs migrations before the Machine starts serving requests, and `/readyz` checks the database connection.

GitHub Actions deploys successful pushes to `main` after the tests and build pass, then checks `https://jam.matteing.com/readyz`. Pull requests run CI only. The `production` environment allows the `main` branch and holds `FLY_API_TOKEN`, a deploy token scoped to `matteing-strawberry`. Rotate it before its one-year expiry. For a manual deployment, run `fly deploy --config fly.server.toml --ha=false` from the repository root. Inspect `fly checks list --app matteing-strawberry` and `fly status --app matteing-strawberry` after deployment. Keep `DATABASE_URL`, `SECRET_KEY_BASE`, and `MUSIC_ENCRYPTION_KEYS` in Fly secrets. Keep a private backup of the encryption keyring alongside database recovery information.

The website uses `MUSIC_SOURCE=strawberry`, `STRAWBERRY_URL=https://jam.matteing.com`, and a server-only `STRAWBERRY_MUSIC_KEY` with the `music:public:read` scope. For rollback, promote the prior website deployment and coordinate polling ownership before restarting the old poller. The listening archive stays in Postgres through a website rollback.

### Service status

Poll `GET /status` without a token. Each participating app returns its ID, state
and current notices. Agent clients notify once for each new notice ID. Remember
active IDs across timeouts and 503 responses. Drop an ID only when a successful
snapshot shows it has cleared. An empty list requires no action.

Public status reports shared decoder health. Account-specific authorization and polling status appear in the owner’s Music view. If Apple returns 403 during polling, Strawberry retries the saved grant after 60 seconds. Two consecutive refusals pause polling and request reconnection. A successful poll clears the first refusal. The Music connection screen
explains what needs attention. Three independent failures in the same decoder
open a notice. An hourly Oban job also resolves known motion covers and uses a
second album to check a suspicious result. Static albums are expected.

Set `MUSIC_MOTION_REFERENCE_ALBUMS` to two distinct comma-separated Apple album IDs to replace the reference covers.

## Muni commutes

Set `SFMTA_API_KEY` on the server for the SFMTA UmoIQ prediction service.
Open **Muni → Locations…** to set Home and Work. Saving a typed address
looks it up with the U.S. Census Geocoder. Alternatively, choose **Coordinates** to enter latitude and longitude. Devices receive only public transit details
and the direction label.

Once both locations are set, saving either one rebuilds both boards. Strawberry
compares direct and one-transfer trips on the six Metro lines using local
platform data. Each leg in **Your commute** shows the next two arrivals and
flags delayed predictions. A direction outside coverage shows no route.

Select `muni:read` and the desired commutes when creating a key. The directory
at `GET /v1/muni/commutes` lists its grants. Fetch a board at
`GET /v1/muni/commutes/:id/arrivals` or join `muni:commute:<id>` on the
authenticated device socket. The join reply and each `arrivals` event carry
the full board. Accept a new revision baseline on each join. Each leg starts
waiting and becomes stale 45 seconds after its last successful refresh.

The planner selects the alighting platform and walking buffer for a transfer. A feasible connection requires fresh predictions for the same
trip at both platforms and a subsequent predicted departure on the next leg.
A missing match leaves the estimate unknown. Remove individual commute grants
in **Muni → Locations…** or revoke the device key in Keychain.
