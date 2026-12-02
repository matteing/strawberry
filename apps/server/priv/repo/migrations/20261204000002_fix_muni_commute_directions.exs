defmodule Strawberry.Repo.Migrations.FixMuniCommuteDirections do
  use Ecto.Migration

  def up do
    # Manual boards have no reliable Home/Work meaning. Their grants cascade.
    execute "DELETE FROM muni_commutes"

    create constraint(:muni_commutes, :fixed_commute_direction,
             check: "label IN ('To work','To home') AND origin_id <> destination_id"
           )

    create unique_index(:muni_commutes, [:owner_id, :label])
  end

  def down do
    drop unique_index(:muni_commutes, [:owner_id, :label])
    drop constraint(:muni_commutes, :fixed_commute_direction)
  end
end
