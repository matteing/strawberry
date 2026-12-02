defmodule Strawberry.Accounts.KeyEvent do
  use Ecto.Schema

  @foreign_key_type :binary_id
  schema "api_key_events" do
    belongs_to :api_key, Strawberry.Accounts.ApiKey
    belongs_to :actor, Strawberry.Accounts.User
    field :action, Ecto.Enum, values: [:created, :revoked]
    timestamps(type: :utc_datetime, updated_at: false)
  end
end
