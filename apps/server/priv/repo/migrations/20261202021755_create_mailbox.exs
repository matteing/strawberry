defmodule Strawberry.Repo.Migrations.CreateMailbox do
  use Ecto.Migration

  def change do
    create table(:mailbox_phrases, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :text, :string, null: false
      add :retired_at, :utc_datetime_usec
      timestamps(type: :utc_datetime_usec)
    end

    create table(:mailbox_messages, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :sender_id, references(:users, type: :binary_id), null: false
      add :recipient_id, references(:users, type: :binary_id), null: false
      add :phrase_id, references(:mailbox_phrases, type: :binary_id), null: false
      add :client_message_id, :binary_id, null: false
      add :phrase_text, :string, null: false
      add :sent_at, :utc_datetime_usec, null: false
      add :read_at, :utc_datetime_usec
    end

    create unique_index(:mailbox_messages, [:sender_id, :client_message_id])
    create index(:mailbox_messages, [:sender_id, :sent_at, :id])
    create index(:mailbox_messages, [:recipient_id, :sent_at, :id])

    create constraint(:mailbox_messages, :different_participants,
             check: "sender_id <> recipient_id"
           )
  end
end
