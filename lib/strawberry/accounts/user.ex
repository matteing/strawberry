defmodule Strawberry.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "users" do
    field :username, :string
    field :password_hash, :string, redact: true
    field :role, Ecto.Enum, values: [:superuser, :regular]
    field :enabled, :boolean, default: true
    timestamps(type: :utc_datetime)
  end

  def credentials(user, username, password) do
    user
    |> change(username: String.downcase(String.trim(username)))
    |> validate_required(:username)
    |> validate_format(:username, ~r/^[a-z0-9][a-z0-9_.-]{1,63}$/)
    |> validate_password(password)
    |> unique_constraint(:username)
  end

  defp validate_password(changeset, password) do
    cond do
      not String.valid?(password) or String.length(password) < 12 or byte_size(password) > 72 ->
        add_error(changeset, :password, "must have at least 12 characters and at most 72 bytes")

      changeset.valid? ->
        put_change(changeset, :password_hash, Bcrypt.hash_pwd_salt(password))

      true ->
        changeset
    end
  end
end
