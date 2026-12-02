defmodule Strawberry.Music.Listen do
  use Ecto.Schema

  schema "music_listens" do
    belongs_to :account, Strawberry.Music.Account
    belongs_to :track, Strawberry.Music.Track
    field :generation, :integer
    field :observed_at, :utc_datetime_usec
  end
end
