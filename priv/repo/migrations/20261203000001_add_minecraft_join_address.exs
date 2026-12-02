defmodule Strawberry.Repo.Migrations.AddMinecraftJoinAddress do
  use Ecto.Migration

  def change do
    alter table(:minecraft_servers) do
      add :join_address, :string
    end
  end
end
