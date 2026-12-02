defmodule StrawberryWeb.MailboxAdminHTML do
  use StrawberryWeb, :html

  embed_templates "mailbox_admin_html/*"

  attr :folder, :string, required: true
  attr :user, :any, required: true

  defp mailbox_header(assigns) do
    ~H"""
    <.header>
      Mailbox
      <:actions>
        <nav class="flex" aria-label="Mailbox folders">
          <.link
            href={~p"/admin/mailbox"}
            class="folder-link"
            aria-current={@folder == "inbox" && "page"}
          ><span>Inbox</span></.link>
          <.link
            href={~p"/admin/mailbox?folder=sent"}
            class="folder-link"
            aria-current={@folder == "sent" && "page"}
          ><span>Sent</span></.link>
          <.link
            :if={@user.role == :superuser}
            href={~p"/admin/mailbox/phrases"}
            class="folder-link"
            aria-current={@folder == "phrases" && "page"}
          ><span>Phrases</span></.link>
        </nav>
      </:actions>
    </.header>
    """
  end
end
