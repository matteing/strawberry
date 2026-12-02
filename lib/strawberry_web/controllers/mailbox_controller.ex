defmodule StrawberryWeb.MailboxController do
  use StrawberryWeb, :controller

  alias Strawberry.Mailbox

  action_fallback StrawberryWeb.ApiFallbackController

  def show(conn, %{"id" => id}) do
    with {:ok, message} <- Mailbox.get_message(conn.assigns.actor, id) do
      json(conn, message_json(message))
    end
  end

  def recipients(conn, _params) do
    with {:ok, recipients} <- Mailbox.recipients(conn.assigns.actor) do
      json(conn, %{self_id: conn.assigns.actor.user_id, data: recipients})
    end
  end

  def phrases(conn, _params) do
    with {:ok, phrases} <- Mailbox.phrases(conn.assigns.actor) do
      json(conn, %{data: Enum.map(phrases, &Map.take(&1, [:id, :text]))})
    end
  end

  def index(conn, params) do
    with {:ok, page} <- Mailbox.list_messages(conn.assigns.actor, params) do
      json(conn, %{data: Enum.map(page.messages, &message_json/1), next_cursor: page.next_cursor})
    end
  end

  def create(conn, _params) do
    with {:ok, {outcome, message}} <- Mailbox.send_message(conn.assigns.actor, conn.body_params) do
      status = if outcome == :created, do: 201, else: 200

      conn
      |> put_resp_header("location", ~p"/v1/mailbox/messages/#{message.id}")
      |> put_status(status)
      |> json(%{id: message.id})
    end
  end

  def read(conn, %{"id" => id}) do
    with {:ok, message} <- Mailbox.mark_read(conn.assigns.actor, id) do
      json(conn, %{id: message.id, read_at: message.read_at})
    end
  end

  defp message_json(message) do
    Map.take(message, [
      :id,
      :sender_id,
      :recipient_id,
      :phrase_id,
      :phrase_text,
      :sent_at,
      :read_at
    ])
  end
end
