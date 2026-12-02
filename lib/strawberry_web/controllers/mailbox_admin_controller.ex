defmodule StrawberryWeb.MailboxAdminController do
  use StrawberryWeb, :controller

  alias Strawberry.Mailbox

  def index(conn, params) do
    case Mailbox.list_messages(conn.assigns.current_user, params) do
      {:ok, page} ->
        render(conn, :index,
          current_user: conn.assigns.current_user,
          folder: Map.get(params, "folder", "inbox"),
          messages: page.messages,
          next_cursor: page.next_cursor
        )

      {:error, _} ->
        send_resp(conn, 422, "Invalid mailbox page")
    end
  end

  def read(conn, %{"id" => id}) do
    case Mailbox.mark_read(conn.assigns.current_user, id) do
      {:ok, _message} -> redirect(conn, to: ~p"/admin/mailbox")
      {:error, :not_found} -> send_resp(conn, 404, "Message not found")
      {:error, _reason} -> send_resp(conn, 500, "Could not mark message as read")
    end
  end

  def phrases(conn, _params), do: render_catalog(conn)

  def create_phrase(conn, params) do
    save_phrase(conn, nil, params["text"])
  end

  def update_phrase(conn, %{"id" => id} = params) do
    save_phrase(conn, id, params["text"])
  end

  def retire_phrase(conn, %{"id" => id}) do
    case Mailbox.retire_phrase(conn.assigns.current_user, id) do
      :ok -> redirect(conn, to: ~p"/admin/mailbox/phrases")
      {:error, :forbidden} -> send_resp(conn, 403, "Forbidden")
      {:error, :not_found} -> send_resp(conn, 404, "Phrase not found")
    end
  end

  defp save_phrase(conn, id, text) do
    case Mailbox.save_phrase(conn.assigns.current_user, id, text) do
      {:ok, _phrase} ->
        redirect(conn, to: ~p"/admin/mailbox/phrases")

      {:error, :forbidden} ->
        send_resp(conn, 403, "Forbidden")

      {:error, :not_found} ->
        send_resp(conn, 404, "Phrase not found")

      {:error, %Ecto.Changeset{}} ->
        conn |> put_status(422) |> render_catalog("Enter a phrase of up to 120 characters.")
    end
  end

  defp render_catalog(conn, error \\ nil) do
    case Mailbox.catalog(conn.assigns.current_user) do
      {:ok, phrases} ->
        render(conn, :phrases,
          current_user: conn.assigns.current_user,
          phrases: phrases,
          error: error
        )

      {:error, :forbidden} ->
        send_resp(conn, 403, "Forbidden")
    end
  end
end
