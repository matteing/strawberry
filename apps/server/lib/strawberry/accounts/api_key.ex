defmodule Strawberry.Accounts.ApiKey do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "api_keys" do
    belongs_to :user, Strawberry.Accounts.User
    field :metric_host_id, :binary_id
    field :minecraft_server_id, :binary_id
    field :label, :string
    field :prefix, :string
    field :digest, :binary, redact: true
    field :scopes, {:array, :string}
    field :expires_at, :utc_datetime
    field :revoked_at, :utc_datetime
    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(key, label) do
    key
    |> cast(%{label: label}, [:label])
    |> validate_required(:label)
    |> validate_length(:label, max: 80)
    |> unique_constraint(:prefix)
    |> unique_constraint(:minecraft_server_id, name: :minecraft_current_writer)
  end
end
