defmodule Strawberry.Mailbox.NotifyParticipants do
  use Oban.Worker, queue: :events

  alias Strawberry.Mailbox.Message
  alias Strawberry.Repo
  alias StrawberryWeb.Endpoint

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"message_id" => id, "event" => event}}) do
    message = Repo.get!(Message, id)
    payload = %{message_id: message.id}

    with :ok <- Endpoint.broadcast("mailbox:#{message.sender_id}", event, payload) do
      Endpoint.broadcast("mailbox:#{message.recipient_id}", event, payload)
    end
  end
end
