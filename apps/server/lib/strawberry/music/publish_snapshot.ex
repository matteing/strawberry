defmodule Strawberry.Music.PublishSnapshot do
  use Oban.Worker, queue: :events
  alias Strawberry.Music
  alias Strawberry.Music.Snapshot

  @impl true
  def perform(%Oban.Job{}) do
    snapshot = Snapshot.build(Music.account())
    Phoenix.PubSub.broadcast(Strawberry.PubSub, "music:snapshots", {:music_snapshot, snapshot})
  end
end
