defmodule Strawberry.Repo.Migrations.ScopeMusicToOwner do
  use Ecto.Migration

  def up do
    # The legacy connection and its history have no reliable owner.
    execute "DELETE FROM music_listens"
    execute "DELETE FROM music_tracks"
    execute "DELETE FROM music_accounts"
    drop constraint(:music_accounts, :one_music_account)

    alter table(:music_accounts) do
      add :owner_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
    end

    create unique_index(:music_accounts, [:owner_id])

    alter table(:music_tracks) do
      add :account_id, references(:music_accounts, on_delete: :delete_all), null: false
    end

    drop unique_index(:music_tracks, [:apple_type, :apple_id])
    create unique_index(:music_tracks, [:account_id, :apple_type, :apple_id])
  end
end
