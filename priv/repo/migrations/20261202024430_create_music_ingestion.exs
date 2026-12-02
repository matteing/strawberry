defmodule Strawberry.Repo.Migrations.CreateMusicIngestion do
  use Ecto.Migration

  def change do
    create table(:music_accounts) do
      add :status, :string, null: false, default: "disconnected"
      add :team_id, :string
      add :key_id, :string
      add :signing_key, :binary
      add :user_token, :binary
      add :credential_revision, :bigint, null: false, default: 0
      add :authorization_digest, :binary
      add :authorization_user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :authorization_expires_at, :utc_datetime_usec
      add :authorization_completed_at, :utc_datetime_usec
      add :verified_at, :utc_datetime_usec
      add :generation, :bigint, null: false, default: 0
      add :revision, :bigint, null: false, default: 0
      add :pending_job_id, :bigint
      add :next_due_at, :utc_datetime_usec
      add :last_attempt_at, :utc_datetime_usec
      add :last_success_at, :utc_datetime_usec
      add :last_error, :string
      add :boot_id, :binary_id
      add :head_key, :string
      add :recent, :map
      add :estimated_started_at, :utc_datetime_usec
      add :playback_expires_at, :utc_datetime_usec
      add :playback_duration_ms, :bigint
    end

    create constraint(:music_accounts, :one_music_account, check: "id = 1")

    execute(
      "INSERT INTO music_accounts (id) VALUES (1)",
      "DELETE FROM music_accounts WHERE id = 1"
    )

    create table(:music_tracks) do
      add :apple_id, :text, null: false
      add :apple_type, :string, null: false
      add :metadata, :map, null: false
    end

    create unique_index(:music_tracks, [:apple_type, :apple_id])

    create table(:music_listens) do
      add :account_id, references(:music_accounts), null: false
      add :track_id, references(:music_tracks), null: false
      add :generation, :bigint, null: false
      add :observed_at, :utc_datetime_usec, null: false
    end

    create unique_index(:music_listens, [:account_id, :generation])
    create index(:music_listens, [:account_id, :observed_at, :id])
  end
end
