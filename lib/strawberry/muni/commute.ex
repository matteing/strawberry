defmodule Strawberry.Muni.Commute do
  use Ecto.Schema
  import Ecto.Changeset
  alias Strawberry.Muni.Catalog
  @primary_key {:id, :binary_id, autogenerate: true}
  schema "muni_commutes" do
    field :owner_id, :binary_id
    field :label, :string
    field :origin_id, :binary_id
    field :destination_id, :binary_id
    field :legs, {:array, :map}, default: []
    field :buffer_minutes, :integer
  end

  def changeset(commute, attrs) do
    commute
    |> cast(attrs, [:label, :origin_id, :destination_id, :legs, :buffer_minutes])
    |> validate_required([:label, :origin_id, :destination_id, :legs])
    |> validate_length(:label, max: 80)
    |> validate_number(:buffer_minutes, greater_than_or_equal_to: 0, less_than_or_equal_to: 120)
    |> validate_change(:legs, fn :legs, legs ->
      if length(legs) in 1..6 and Enum.all?(legs, &Catalog.valid_leg?/1),
        do: [],
        else: [legs: "choose a platform and destination for each leg"]
    end)
    |> foreign_key_constraint(:origin_id)
    |> foreign_key_constraint(:destination_id)
  end
end
