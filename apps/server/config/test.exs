import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :strawberry, Strawberry.Repo,
  username: System.get_env("STRAWBERRY_PGUSER", "postgres"),
  password: System.get_env("STRAWBERRY_PGPASSWORD", "postgres"),
  hostname: System.get_env("STRAWBERRY_PGHOST", "127.0.0.1"),
  port: String.to_integer(System.get_env("STRAWBERRY_PGPORT", "5432")),
  database: "strawberry_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :strawberry, StrawberryWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "OyCOsSdKkI3L7io8a/XdRpKjA/Y3PGFlyLXNiwawxSW5hJqJiaNrR9qG+qyZMJ0x",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

config :bcrypt_elixir, log_rounds: 4
config :strawberry, Oban, testing: :manual

config :strawberry, :music_encryption_keys, %{1 => :binary.copy(<<83>>, 32)}
config :strawberry, :music_http_options, plug: {Req.Test, Strawberry.Music.AppleClient}

config :strawberry, :artwork_http_options, plug: {Req.Test, Strawberry.Music.Artwork}

config :strawberry, :muni_poll, false
config :strawberry, :muni_geocoder_options, plug: {Req.Test, Strawberry.Muni.Geocoder}
