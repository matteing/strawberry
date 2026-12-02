<h1 align="center"><img src="docs/strawberry.svg" alt="strawberry" width="244"></h1>

Strawberry is a self-hosted home for small APIs. Each app gets a place in the same backoffice, with user accounts, scoped device keys, and PostgreSQL storage. Phoenix Channels deliver updates to connected devices, and Oban runs background jobs.

- **Mailbox** lets two people exchange short messages from a shared phrase list. A device marks a message read when it displays it. Both participants receive the update over a private channel.
- **Music** polls Apple Music, keeps a history of observed track changes, and estimates playback position while a snapshot is fresh. The backoffice handles connection, reauthorization, and signing-key rotation.

## Run locally

Start PostgreSQL and install Elixir 1.18 with Erlang/OTP 28. The default database connection is `postgres:postgres@127.0.0.1:5432`.

```sh
git clone https://github.com/matteing/strawberry.git
cd strawberry
mix setup
```

Set `STRAWBERRY_ADMIN_USERNAME`, `STRAWBERRY_ADMIN_PASSWORD`, `STRAWBERRY_USER_USERNAME`, and `STRAWBERRY_USER_PASSWORD` in your shell. Choose distinct usernames and passwords of at least 12 characters and at most 72 bytes. Create the two accounts once, then start Phoenix.

```sh
mix run --no-start -e 'Strawberry.Release.bootstrap()'
mix phx.server
```

Open the [backoffice](http://localhost:4000/admin) to create a device key. To try it, give the key Mailbox read access and set `STRAWBERRY_KEY` in your shell.

```sh
curl --header "Authorization: Bearer ${STRAWBERRY_KEY}" \
  http://localhost:4000/v1/mailbox/phrases
```

The [OpenAPI specification](openapi.json) describes the REST endpoints. The [Hurl examples](test/http) exercise them against a running instance. See the [guide](docs/guide.md) for Apple Music setup, socket events, adding an app, and running a release.

## License

Strawberry is [MIT licensed](LICENSE). The bundled fonts retain their own terms for [Young Serif](priv/static/fonts/YoungSerif-LICENSE.txt) and [Sergio Hand](priv/static/fonts/SergioHand-NOTICE.txt).
