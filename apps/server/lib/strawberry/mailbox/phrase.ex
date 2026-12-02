defmodule Strawberry.Mailbox.Phrase do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "mailbox_phrases" do
    field :text, :string
    field :retired_at, :utc_datetime_usec
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(phrase, text) do
    phrase
    |> cast(%{text: text}, [:text])
    |> update_change(:text, &String.trim/1)
    |> validate_required(:text)
    |> validate_length(:text, max: 120)
  end
end
