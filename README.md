<h1 align="center"><img src="docs/strawberry.svg" alt="strawberry" width="244"></h1>

My home for smol apps, IoT APIs and experiments.

- **📬 Mailbox** lets two BUSY Bars send messages to each other.
- **Music** is an API in progress for what I’m listening to now and what I’ve played on my personal Apple Music account.

## Why I built it

I kept needing small, authenticated APIs for personal projects. My BUSY Bar needs to reach its mailbox when I’m away from home, and collecting my Apple Music history takes a scheduled job and somewhere to keep the results. I wanted one place to run those apps around the clock, reachable from outside my home server’s VPN.

Strawberry gives them a Postgres database and a backoffice where I can manage messages, connections, and device keys. Realtime events are the fun part. When one BUSY Bar sends a message, the other can light up as soon as it arrives.

## Getting Started

Install Elixir 1.18 and Erlang/OTP 28. Start PostgreSQL, then run the following from the repo.

```sh
mix setup
mix phx.server
```

[Create the two accounts](docs/guide.md#run-locally), then sign in to the [backoffice](http://localhost:4000/admin).

## Why Strawberry?

Idk, it's a tasty fruit. It's wholesome.

## License

[MIT](LICENSE). Bundled fonts follow their own terms. [Young Serif](priv/static/fonts/YoungSerif-LICENSE.txt) · [Sergio Hand](priv/static/fonts/SergioHand-NOTICE.txt).
