defmodule Strawberry.Mailbox do
  import Ecto.Query

  alias Strawberry.Accounts.User
  alias Strawberry.Mailbox.{Message, NotifyParticipants, Phrase}
  alias Strawberry.Repo

  def recipients(actor) do
    with {:ok, user_id} <- authorize_operation(actor, :recipients) do
      query =
        from user in User,
          where: user.enabled and user.id != ^user_id,
          order_by: user.username,
          select: %{id: user.id, username: user.username}

      {:ok, Repo.all(query)}
    end
  end

  def phrases(actor) do
    with {:ok, _user_id} <- authorize_operation(actor, :phrases) do
      query =
        from phrase in Phrase,
          where: is_nil(phrase.retired_at),
          order_by: [phrase.inserted_at, phrase.id]

      {:ok, Repo.all(query)}
    end
  end

  def catalog(%User{role: :superuser, enabled: true}) do
    {:ok, Repo.all(from phrase in Phrase, order_by: [desc: phrase.inserted_at, desc: phrase.id])}
  end

  def catalog(_actor), do: {:error, :forbidden}

  def save_phrase(%User{role: :superuser, enabled: true}, nil, text) do
    %Phrase{} |> Phrase.changeset(text) |> Repo.insert()
  end

  def save_phrase(%User{role: :superuser, enabled: true}, id, text) do
    with {:ok, phrase} <- fetch_phrase(id) do
      phrase |> Phrase.changeset(text) |> Repo.update()
    end
  end

  def save_phrase(_actor, _id, _text), do: {:error, :forbidden}

  def retire_phrase(%User{role: :superuser, enabled: true}, id) do
    with {:ok, phrase} <- fetch_phrase(id) do
      query = from p in Phrase, where: p.id == ^phrase.id and is_nil(p.retired_at)
      now = DateTime.utc_now()
      Repo.update_all(query, set: [retired_at: now, updated_at: now])
      :ok
    end
  end

  def retire_phrase(_actor, _id), do: {:error, :forbidden}

  def send_message(actor, attrs) do
    with {:ok, sender_id} <- authorize_operation(actor, :send),
         {:ok, request} <- cast_send(attrs),
         true <- sender_id != request.recipient_id do
      Repo.transact(fn ->
        # Serialize sends before checking the idempotency key so a retry sees the
        # first committed receipt, even if the phrase has since been retired.
        Repo.one!(from user in User, where: user.id == ^sender_id, lock: "FOR NO KEY UPDATE")
        identity = [sender_id: sender_id, client_message_id: request.client_message_id]

        case Repo.get_by(Message, identity) do
          nil -> insert_message(sender_id, request)
          message -> replay_send(message, request)
        end
      end)
    else
      false -> {:error, :invalid_input}
      {:error, _reason} = error -> error
    end
  end

  def list_messages(actor, params) do
    with {:ok, user_id} <- authorize_operation(actor, :list),
         {:ok, folder} <- folder(params["folder"]),
         {:ok, unread} <- unread_filter(folder, params["unread"]),
         {:ok, limit} <- limit(params["limit"]),
         {:ok, cursor} <- decode_cursor(params["cursor"]) do
      query = messages_for(user_id, folder)
      query = if unread, do: where(query, [message], is_nil(message.read_at)), else: query
      query = before_cursor(query, cursor)

      rows =
        Repo.all(
          from message in query,
            order_by: [desc: message.sent_at, desc: message.id],
            limit: ^(limit + 1)
        )

      {messages, remaining} = Enum.split(rows, limit)
      next_cursor = if remaining == [], do: nil, else: encode_cursor(List.last(messages))

      {:ok, %{messages: messages, next_cursor: next_cursor}}
    end
  end

  def get_message(actor, id) do
    with {:ok, user_id} <- authorize_operation(actor, :show),
         {:ok, id} <- cast_message_id(id) do
      case Repo.one(
             from m in Message,
               where: m.id == ^id and (m.sender_id == ^user_id or m.recipient_id == ^user_id)
           ) do
        nil -> {:error, :not_found}
        message -> {:ok, message}
      end
    end
  end

  def mark_read(actor, id) do
    with {:ok, user_id} <- authorize_operation(actor, :mark_read),
         {:ok, id} <- cast_message_id(id) do
      query =
        from message in Message,
          where: message.id == ^id and message.recipient_id == ^user_id,
          lock: "FOR UPDATE"

      # Serialize displays of the same message so only the first queues a receipt.
      Repo.transact(fn ->
        case Repo.one(query) do
          nil -> {:error, :not_found}
          %Message{read_at: nil} = message -> record_display(message)
          message -> {:ok, message}
        end
      end)
    end
  end

  @operations [:recipients, :phrases, :list, :show, :send, :mark_read]
  def operations(actor),
    do: Enum.filter(@operations, &match?({:ok, _}, authorize_operation(actor, &1)))

  defp authorize_operation(actor, :mark_read) do
    with {:ok, _} <- authorize(actor, :write), do: authorize(actor, :read)
  end

  defp authorize_operation(actor, :send), do: authorize(actor, :write)

  defp authorize_operation(actor, operation)
       when operation in [:recipients, :phrases, :list, :show],
       do: authorize(actor, :read)

  def authorize(%User{id: id, enabled: true}, _access), do: {:ok, id}

  def authorize(%{user_id: id, scopes: scopes}, access) when is_list(scopes) do
    if "mailbox:#{access}" in scopes, do: {:ok, id}, else: {:error, :forbidden}
  end

  def authorize(_actor, _access), do: {:error, :forbidden}

  defp fetch_phrase(id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %Phrase{} = phrase <- Repo.get(Phrase, id) do
      {:ok, phrase}
    else
      _ -> {:error, :not_found}
    end
  end

  defp cast_send(attrs) do
    with {:ok, recipient_id} <- Ecto.UUID.cast(attrs["recipient_id"]),
         {:ok, phrase_id} <- Ecto.UUID.cast(attrs["phrase_id"]),
         {:ok, client_message_id} <- Ecto.UUID.cast(attrs["client_message_id"]) do
      {:ok,
       %{recipient_id: recipient_id, phrase_id: phrase_id, client_message_id: client_message_id}}
    else
      _ -> {:error, :invalid_input}
    end
  end

  defp cast_message_id(id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} -> {:ok, id}
      :error -> {:error, :not_found}
    end
  end

  defp insert_message(sender_id, request) do
    # Hold the phrase through commit so a concurrent edit or retirement waits
    # until the message has captured its text.
    phrase_query =
      from phrase in Phrase,
        where: phrase.id == ^request.phrase_id and is_nil(phrase.retired_at),
        lock: "FOR SHARE"

    with %User{} <- Repo.get_by(User, id: request.recipient_id, enabled: true),
         %Phrase{} = phrase <- Repo.one(phrase_query) do
      message = %Message{
        sender_id: sender_id,
        recipient_id: request.recipient_id,
        phrase_id: phrase.id,
        client_message_id: request.client_message_id,
        phrase_text: phrase.text,
        sent_at: DateTime.utc_now()
      }

      with {:ok, message} <- Repo.insert(message),
           {:ok, _job} <- enqueue_notification(message, "message_sent") do
        {:ok, {:created, message}}
      end
    else
      nil -> {:error, :invalid_input}
    end
  end

  defp replay_send(message, request) do
    if message.recipient_id == request.recipient_id and message.phrase_id == request.phrase_id do
      {:ok, {:replayed, message}}
    else
      {:error, :idempotency_conflict}
    end
  end

  defp record_display(message) do
    with {:ok, message} <-
           Repo.update(Ecto.Changeset.change(message, read_at: DateTime.utc_now())),
         {:ok, _job} <- enqueue_notification(message, "message_read") do
      {:ok, message}
    end
  end

  defp enqueue_notification(message, event) do
    Oban.insert(NotifyParticipants.new(%{message_id: message.id, event: event}))
  end

  defp messages_for(user_id, :inbox),
    do: from(message in Message, where: message.recipient_id == ^user_id)

  defp messages_for(user_id, :sent),
    do: from(message in Message, where: message.sender_id == ^user_id)

  defp folder(nil), do: {:ok, :inbox}
  defp folder("inbox"), do: {:ok, :inbox}
  defp folder("sent"), do: {:ok, :sent}
  defp folder(_), do: {:error, :invalid_input}

  defp unread_filter(:inbox, "true"), do: {:ok, true}
  defp unread_filter(_folder, value) when value in [nil, "false"], do: {:ok, false}
  defp unread_filter(_folder, _value), do: {:error, :invalid_input}

  defp limit(nil), do: {:ok, 25}

  defp limit(value) when is_binary(value) do
    case Integer.parse(value) do
      {limit, ""} when limit in 1..100 -> {:ok, limit}
      _ -> {:error, :invalid_input}
    end
  end

  defp limit(_value), do: {:error, :invalid_input}

  defp encode_cursor(message) do
    Base.url_encode64("#{DateTime.to_iso8601(message.sent_at)}|#{message.id}", padding: false)
  end

  defp decode_cursor(nil), do: {:ok, nil}

  defp decode_cursor(cursor) when is_binary(cursor) and byte_size(cursor) <= 128 do
    with {:ok, decoded} <- Base.url_decode64(cursor, padding: false),
         [timestamp, id] <- :binary.split(decoded, "|"),
         {:ok, timestamp, 0} <- DateTime.from_iso8601(timestamp),
         {:ok, id} <- Ecto.UUID.cast(id) do
      {:ok, {timestamp, id}}
    else
      _ -> {:error, :invalid_input}
    end
  end

  defp decode_cursor(_cursor), do: {:error, :invalid_input}

  defp before_cursor(query, nil), do: query

  # Match both sort keys so messages with the same timestamp can span pages.
  defp before_cursor(query, {timestamp, id}) do
    where(
      query,
      [message],
      message.sent_at < ^timestamp or (message.sent_at == ^timestamp and message.id < ^id)
    )
  end
end
