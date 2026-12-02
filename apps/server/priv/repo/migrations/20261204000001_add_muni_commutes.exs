defmodule Strawberry.Repo.Migrations.AddMuniCommutes do
  use Ecto.Migration

  def change do
    create table(:muni_places, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :owner_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :label, :string, null: false
      add :street_address, :text
      add :latitude, :float, null: false
      add :longitude, :float, null: false
    end

    create unique_index(:muni_places, [:id, :owner_id])

    create table(:muni_commutes, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :owner_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :label, :string, null: false

      add :origin_id, references(:muni_places, type: :binary_id, with: [owner_id: :owner_id]),
        null: false

      add :destination_id,
          references(:muni_places, type: :binary_id, with: [owner_id: :owner_id]),
          null: false

      add :legs, {:array, :map}, null: false
      add :buffer_minutes, :integer
    end

    create table(:muni_grants, primary_key: false) do
      add :key_id, references(:api_keys, type: :binary_id, on_delete: :delete_all),
        primary_key: true

      add :commute_id, references(:muni_commutes, type: :binary_id, on_delete: :delete_all),
        primary_key: true
    end
  end
end
