defmodule Strawberry.Muni.Grant do
  use Ecto.Schema
  @primary_key false
  schema "muni_grants" do
    field :key_id, :binary_id, primary_key: true
    field :commute_id, :binary_id, primary_key: true
  end
end
