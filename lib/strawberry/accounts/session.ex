defmodule Strawberry.Accounts.Session do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "login_sessions" do
    belongs_to :user, Strawberry.Accounts.User
    field :digest, :binary, redact: true
    field :expires_at, :utc_datetime
    timestamps(type: :utc_datetime, updated_at: false)
  end
end
