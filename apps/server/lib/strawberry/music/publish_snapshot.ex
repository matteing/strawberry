defmodule Strawberry.Music.PublishSnapshot do
  use Oban.Worker, queue: :events
  alias Strawberry.{Music, Repo}
  alias Strawberry.Music.{Account, Snapshot}

  @impl true
  def perform(%Oban.Job{args: %{"account_id" => id}}) do
    if account = Repo.get(Account, id) do
      Phoenix.PubSub.broadcast(
        Strawberry.PubSub,
        Music.topic(account.owner_id),
        {:music_snapshot, Snapshot.build(account)}
      )
    end

    :ok
  end

  # Jobs queued before owner-scoping carry no account.
  def perform(%Oban.Job{}), do: :discard
end
