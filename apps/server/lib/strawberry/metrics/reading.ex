defmodule Strawberry.Metrics.Reading do
  use Ecto.Schema

  schema "metric_readings" do
    field :host_id, :binary_id
    field :name, :string
    field :value, :float
    field :at, :utc_datetime_usec
  end
end
