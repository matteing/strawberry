FROM golang:1.26.5-bookworm AS renderer
RUN CGO_ENABLED=0 go install github.com/matteing/busyctl/busyctl/cmd/jam-render@68442476e754986bf4ef3e9e0ef8a5e7dfd5992f

FROM hexpm/elixir:1.18.4-erlang-28.1-debian-bookworm-20260610-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential git ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV MIX_ENV=prod
RUN mix local.hex --force && mix local.rebar --force
COPY apps/server/mix.exs apps/server/mix.lock ./
COPY apps/server/config/config.exs apps/server/config/prod.exs config/
RUN mix deps.get --only prod && mix deps.compile
COPY apps/server/lib lib
COPY apps/server/priv priv
COPY apps/server/assets assets
RUN mix compile && mix assets.setup && mix assets.deploy
COPY apps/server/config/runtime.exs config/
RUN mix release

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libstdc++6 libncurses6 libssl3 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=renderer /go/bin/jam-render /usr/local/bin/
COPY --from=build --chown=nobody:nogroup /app/_build/prod/rel/strawberry ./
USER nobody
ENV LANG=C.UTF-8 PHX_SERVER=true PORT=8080
EXPOSE 8080
CMD ["/app/bin/strawberry", "start"]
