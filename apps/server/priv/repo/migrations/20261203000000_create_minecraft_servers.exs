defmodule Strawberry.Repo.Migrations.CreateMinecraftServers do
  use Ecto.Migration

  def change do
    create table(:minecraft_servers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :owner_id, references(:users, type: :binary_id), null: false
      add :name, :string, null: false
    end

    alter table(:api_keys) do
      add :minecraft_server_id, references(:minecraft_servers, type: :binary_id)
    end

    create index(:api_keys, [:minecraft_server_id])

    create unique_index(:api_keys, [:minecraft_server_id],
             where: "revoked_at IS NULL AND scopes @> ARRAY['minecraft:write']::varchar[]",
             name: :minecraft_current_writer
           )
  end
end
