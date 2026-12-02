defmodule Strawberry.Repo.Migrations.SeedMailboxPhrases do
  use Ecto.Migration

  def up do
    execute """
    INSERT INTO mailbox_phrases (id, text, inserted_at, updated_at)
    VALUES
      ('faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a1', 'Thinking of you', timezone('utc', now()), timezone('utc', now())),
      ('faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a2', 'I love you', timezone('utc', now()), timezone('utc', now())),
      ('faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a3', 'Sending a hug', timezone('utc', now()), timezone('utc', now()))
    """
  end

  def down do
    execute """
    DELETE FROM mailbox_phrases
    WHERE id IN (
      'faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a1',
      'faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a2',
      'faabd4d0-d6e1-4cd6-afa9-ab8cce6df9a3'
    )
    """
  end
end
