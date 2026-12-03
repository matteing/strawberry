defmodule Strawberry.Metrics.Pruner do
  use Oban.Worker, queue: :maintenance
  @impl true
  def perform(_job) do
    Strawberry.Metrics.prune()
    :ok
  end
end
