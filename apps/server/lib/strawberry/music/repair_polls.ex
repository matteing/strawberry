defmodule Strawberry.Music.RepairPolls do
  use Oban.Worker, queue: :maintenance, max_attempts: 3
  import Ecto.Query
  alias Strawberry.{Repo, Music}
  alias Strawberry.Music.Account

  @impl Oban.Worker
  def perform(_job) do
    ids =
      Repo.all(
        from a in Account,
          join: u in Strawberry.Accounts.User,
          on: u.id == a.owner_id,
          where:
            u.enabled and u.role == :superuser and a.status in [:scheduled, :healthy, :degraded],
          select: a.id
      )

    Enum.reduce_while(ids, :ok, fn id, :ok ->
      case Music.repair_poll(id) do
        {:ok, _} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end
