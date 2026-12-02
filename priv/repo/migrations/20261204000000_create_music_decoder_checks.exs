defmodule Strawberry.Repo.Migrations.CreateMusicDecoderChecks do
  use Ecto.Migration

  def change do
    create table(:music_decoder_checks, primary_key: false) do
      add :name, :text, primary_key: true
      add :failures, :integer, null: false, default: 0
      add :reason, :text
      add :first_failed_at, :utc_datetime_usec
      add :last_failed_at, :utc_datetime_usec
      add :last_success_at, :utc_datetime_usec
      add :notice_id, :uuid
      add :last_probe_hour, :bigint
      add :last_failed_job, :bigint
    end
  end
end
