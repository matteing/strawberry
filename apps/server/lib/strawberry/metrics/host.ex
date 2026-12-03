defmodule Strawberry.Metrics.Host do
  use Ecto.Schema
  @primary_key {:id, :binary_id, autogenerate: true}
  schema "metric_hosts" do
    field :user_id, :binary_id
    field :namespace, :string
    field :name, :string
    field :names, {:array, :string}, default: []
  end
end
