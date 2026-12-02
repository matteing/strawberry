defmodule Strawberry.Repo.Migrations.AssignMuniPlaceRoles do
  use Ecto.Migration

  def up do
    alter table(:muni_places), do: add(:role, :string)

    execute """
    UPDATE muni_places p SET role = CASE WHEN p.id = c.origin_id THEN 'home' ELSE 'work' END
    FROM muni_commutes c WHERE c.label = 'To work' AND p.owner_id = c.owner_id
    AND p.id IN (c.origin_id,c.destination_id)
    """

    execute """
    WITH named AS (
      SELECT id,owner_id,lower(trim(label)) AS role,
      count(*) OVER (PARTITION BY owner_id,lower(trim(label))) AS matches
      FROM muni_places WHERE role IS NULL AND lower(trim(label)) IN ('home','work')
    )
    UPDATE muni_places p SET role = n.role FROM named n WHERE p.id=n.id AND n.matches=1
    AND NOT EXISTS (SELECT 1 FROM muni_places taken WHERE taken.owner_id=n.owner_id AND taken.role=n.role)
    """

    create unique_index(:muni_places, [:owner_id, :role])
    create constraint(:muni_places, :valid_place_role, check: "role IN ('home','work')")
  end

  def down do
    drop constraint(:muni_places, :valid_place_role)
    drop unique_index(:muni_places, [:owner_id, :role])
    alter table(:muni_places), do: remove(:role)
  end
end
