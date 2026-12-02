defmodule Strawberry.Repo.Migrations.CreateAuthTables do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :username, :string, null: false
      add :password_hash, :string, null: false
      add :role, :string, null: false
      add :enabled, :boolean, null: false, default: true
      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:username])
    create constraint(:users, :valid_role, check: "role IN ('superuser', 'regular')")

    create table(:login_sessions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :digest, :binary, null: false
      add :expires_at, :utc_datetime, null: false
      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:login_sessions, [:digest])
    create index(:login_sessions, [:user_id])

    create table(:api_keys, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id), null: false
      add :label, :string, null: false
      add :prefix, :string, null: false
      add :digest, :binary, null: false
      add :scopes, {:array, :string}, null: false
      add :expires_at, :utc_datetime
      add :revoked_at, :utc_datetime
      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:api_keys, [:prefix])
    create index(:api_keys, [:user_id])

    create table(:api_key_events) do
      add :api_key_id, references(:api_keys, type: :binary_id), null: false
      add :actor_id, references(:users, type: :binary_id), null: false
      add :action, :string, null: false
      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:api_key_events, [:api_key_id])
  end
end
