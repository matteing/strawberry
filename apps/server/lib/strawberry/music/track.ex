defmodule Strawberry.Music.Track do
  use Ecto.Schema

  schema "music_tracks" do
    belongs_to :account, Strawberry.Music.Account
    field :apple_id, :string
    field :apple_type, :string
    field :metadata, :map
  end
end
