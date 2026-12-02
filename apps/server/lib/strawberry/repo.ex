defmodule Strawberry.Repo do
  use Ecto.Repo,
    otp_app: :strawberry,
    adapter: Ecto.Adapters.Postgres
end
