defmodule Strawberry.Muni.Place do
  use Ecto.Schema
  import Ecto.Changeset
  @primary_key {:id, :binary_id, autogenerate: true}
  schema "muni_places" do
    field :owner_id, :binary_id
    field :role, :string
    field :label, :string
    field :street_address, :string, redact: true
    field :latitude, :float, redact: true
    field :longitude, :float, redact: true
  end

  def changeset(place, attrs) do
    place
    |> cast(attrs, [:label, :street_address, :latitude, :longitude])
    |> validate_required([:label, :latitude, :longitude])
    |> validate_length(:label, max: 80)
    |> validate_length(:street_address, max: 500)
    |> validate_number(:latitude, greater_than_or_equal_to: -90, less_than_or_equal_to: 90)
    |> validate_number(:longitude, greater_than_or_equal_to: -180, less_than_or_equal_to: 180)
  end
end
