defmodule Strawberry.Music.Account do
  use Ecto.Schema

  schema "music_accounts" do
    field :owner_id, :binary_id

    field :status, Ecto.Enum,
      values: [
        :disconnected,
        :scheduled,
        :healthy,
        :degraded,
        :needs_reauthorization,
        :signing_key_error,
        :configuration_error
      ]

    field :team_id, :string
    field :key_id, :string
    field :signing_key, :binary, redact: true
    field :user_token, :binary, redact: true
    field :credential_revision, :integer
    field :authorization_digest, :binary, redact: true
    field :authorization_user_id, :binary_id
    field :authorization_expires_at, :utc_datetime_usec
    field :authorization_completed_at, :utc_datetime_usec
    field :verified_at, :utc_datetime_usec
    field :generation, :integer
    field :revision, :integer
    field :pending_job_id, :integer
    field :next_due_at, :utc_datetime_usec
    field :last_attempt_at, :utc_datetime_usec
    field :last_success_at, :utc_datetime_usec
    field :last_error, :string
    field :boot_id, :binary_id
    field :head_key, :string
    field :recent, :map
    field :estimated_started_at, :utc_datetime_usec
    field :playback_expires_at, :utc_datetime_usec
    field :playback_duration_ms, :integer
  end
end
