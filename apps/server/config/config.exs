# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :strawberry,
  ecto_repos: [Strawberry.Repo],
  generators: [timestamp_type: :utc_datetime]

config :strawberry, Strawberry.Repo, log: false

config :strawberry, :music_poll_interval_seconds, 15

config :strawberry, :motion_reference_albums, ["1499378108", "1649434004"]

config :strawberry, Oban,
  repo: Strawberry.Repo,
  queues: [events: 2, maintenance: 1, music_poll: 1],
  cron: [
    crontab: [
      {"* * * * *", Strawberry.Music.RepairPolls},
      {"0 * * * *", Strawberry.Music.CheckMotionArtwork}
    ]
  ],
  pruner: [max_age: 86_400]

config :phoenix, :filter_parameters, [
  "place",
  "latitude",
  "longitude",
  "street_address",
  "password",
  "token",
  "secret",
  "authorization",
  "signing_key",
  "nonce"
]

# Configure the endpoint
config :strawberry, StrawberryWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: StrawberryWeb.ErrorHTML, json: StrawberryWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Strawberry.PubSub,
  live_view: [signing_salt: "d5hr8qot"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  strawberry: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  strawberry: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
