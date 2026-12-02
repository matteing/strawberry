<h1 align="center"><img src="docs/strawberry.svg" alt="strawberry" width="244"></h1>

My home for smol apps, IoT APIs and experiments.

- **📬 Mailbox** lets two BUSY Bars send messages to each other.
- **🎵 Music** tracks what I’m listening to on my personal Apple Music account and keeps my listening history. The backoffice works today, and the API is in progress.

## Why I built it

I kept needing small, authenticated APIs for personal projects. My BUSY Bar needs to reach its mailbox when I’m away from home, and collecting my Apple Music history takes a scheduled job and somewhere to keep the results. I wanted one place to run those apps around the clock, reachable from outside my home server’s VPN.

Strawberry gives them a Postgres database and a backoffice where I can manage messages, connections, and device keys. Realtime events are the fun part. When one BUSY Bar sends a message, the other can light up as soon as it arrives.

## Stack

- **Elixir and Phoenix** let the HTTP API, backoffice, and device connections live in one application. Phoenix Channels give each mailbox a private WebSocket channel for new messages and read receipts.
- **PostgreSQL and Ecto** keep the state I care about, from the first time a message was read to the tracks I played last week. Each app owns its tables and migrations.
- **Oban** uses that same database for background jobs. Apple Music polls can retry after an outage, and a mailbox notification can be queued in the same transaction that saves the message.

When I add an app, I give it routes, a backoffice screen, and a set of permissions for device keys. It shares the existing login and navigation. [Adding an app](docs/guide.md#add-an-app)

## Getting Started

Install Elixir 1.18 and Erlang/OTP 28. Start PostgreSQL, then run the following from the repo.

```sh
mix setup
mix phx.server
```

[Create the two accounts](docs/guide.md#run-locally), then sign in to the [backoffice](http://localhost:4000/admin).

For a first API call, create a Mailbox key with read access and try `GET /v1/mailbox/phrases`. The [Hurl examples](test/http) show the requests, and the [OpenAPI spec](openapi.json) describes the responses.

## Why Strawberry?

Idk, it's a tasty fruit. It's wholesome.

## License

[MIT](LICENSE). Bundled fonts follow their own terms. [Young Serif](priv/static/fonts/YoungSerif-LICENSE.txt) · [Sergio Hand](priv/static/fonts/SergioHand-NOTICE.txt).
