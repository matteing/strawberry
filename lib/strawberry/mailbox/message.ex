defmodule Strawberry.Mailbox.Message do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "mailbox_messages" do
    belongs_to :sender, Strawberry.Accounts.User
    belongs_to :recipient, Strawberry.Accounts.User
    belongs_to :phrase, Strawberry.Mailbox.Phrase
    field :client_message_id, :binary_id
    field :phrase_text, :string
    field :sent_at, :utc_datetime_usec
    field :read_at, :utc_datetime_usec
  end
end
