defmodule Strawberry.Repo.Migrations.CreateMetricsStorage do
  use Ecto.Migration

  def change do
    create table(:metric_hosts, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :namespace, :string, size: 63, null: false
      add :name, :string, size: 63, null: false
      add :names, {:array, :string}, null: false, default: []
    end

    create unique_index(:metric_hosts, [:user_id, :namespace, :name])
    create unique_index(:metric_hosts, [:id, :user_id])

    alter table(:api_keys) do
      add :metric_host_id, references(:metric_hosts, type: :binary_id, with: [user_id: :user_id]),
        null: true
    end

    create table(:metric_readings) do
      add :host_id, references(:metric_hosts, type: :binary_id, on_delete: :delete_all),
        null: false

      add :name, :string, size: 63, null: false
      add :value, :float, null: false
      add :at, :utc_datetime_usec, null: false
    end

    create index(:metric_readings, [:host_id, :name, :id])
    create index(:metric_readings, [:at])
  end
end
