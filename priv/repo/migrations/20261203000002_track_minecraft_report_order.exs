defmodule Strawberry.Repo.Migrations.TrackMinecraftReportOrder do
  use Ecto.Migration

  def change do
    alter table(:minecraft_servers) do
      add :report_generation, :bigint, null: false, default: 0
      add :report_sequence, :bigint, null: false, default: 0
    end
  end
end
