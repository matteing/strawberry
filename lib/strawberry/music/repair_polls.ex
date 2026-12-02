defmodule Strawberry.Music.RepairPolls do
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  @impl Oban.Worker
  def perform(_job) do
    case Strawberry.Music.repair_poll() do
      {:ok, _account} -> :ok
      {:error, _reason} -> {:error, :repair_failed}
    end
  end
end
