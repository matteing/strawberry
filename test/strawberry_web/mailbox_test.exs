defmodule StrawberryWeb.MailboxTest do
  use StrawberryWeb.ConnCase
  use Oban.Testing, repo: Strawberry.Repo
  import Phoenix.ChannelTest

  alias Strawberry.{Accounts, Mailbox, Repo}
  alias Strawberry.Mailbox.{Message, NotifyParticipants}
  alias StrawberryWeb.DeviceSocket

  @password "local-mailbox-test-password"

  setup do
    {:ok, sender} = Accounts.bootstrap_user(:superuser, "mailbox-admin", @password)
    {:ok, recipient} = Accounts.bootstrap_user(:regular, "mailbox-recipient", @password)
    {:ok, other} = Accounts.bootstrap_user(:regular, "mailbox-other", @password)
    {:ok, phrase} = Mailbox.save_phrase(sender, nil, "Thinking of you!")
    {:ok, second_phrase} = Mailbox.save_phrase(sender, nil, "Sending a hug!")

    %{
      sender: sender,
      recipient: recipient,
      other: other,
      phrase: phrase,
      second_phrase: second_phrase,
      sender_key: key_for(sender),
      recipient_key: key_for(recipient),
      other_key: key_for(other),
      write_key: key_for(sender, "write_only")
    }
  end

  test "offline send, idempotent retry, first display receipt, and historical phrase", context do
    %{
      conn: conn,
      sender: sender,
      recipient: recipient,
      phrase: phrase,
      second_phrase: second_phrase
    } = context

    attrs = send_attrs(recipient, phrase)
    sender_conn = bearer(conn, context.sender_key)
    recipient_conn = bearer(conn, context.recipient_key)

    assert %{"data" => recipients, "self_id" => self_id} =
             json_response(get(sender_conn, "/v1/mailbox/recipients"), 200)

    assert self_id == sender.id
    assert Enum.any?(recipients, &(&1["id"] == recipient.id))
    refute Enum.any?(recipients, &(&1["id"] == sender.id))
    assert %{"data" => phrases} = json_response(get(sender_conn, "/v1/mailbox/phrases"), 200)
    assert Enum.any?(phrases, &(&1["id"] == phrase.id))

    writer = bearer(conn, context.write_key)
    assert json_response(get(writer, "/v1/mailbox/messages"), 403)
    created = post(writer, "/v1/mailbox/messages", attrs)
    assert %{"id" => id} = json_response(created, 201)
    member = "/v1/mailbox/messages/#{id}"
    assert get_resp_header(created, "location") == [member]

    for participant <- [sender_conn, recipient_conn] do
      assert %{"id" => ^id, "read_at" => nil} = json_response(get(participant, member), 200)
    end

    assert response(get(writer, member), 403)
    assert response(get(bearer(conn, context.other_key), member), 404)

    assert response(
             post(
               put_req_header(writer, "content-type", "text/plain"),
               "/v1/mailbox/messages",
               "hello"
             ),
             415
           )

    assert_error_sent 400, fn -> post(writer, "/v1/mailbox/messages", "{") end
    assert %{"id" => ^id} = json_response(post(writer, "/v1/mailbox/messages", attrs), 200)

    conflict = post(writer, "/v1/mailbox/messages", %{attrs | phrase_id: second_phrase.id})
    assert %{"code" => "idempotency_conflict"} = json_response(conflict, 409)
    assert Repo.aggregate(Message, :count) == 1
    assert length(all_enqueued(worker: NotifyParticipants, args: %{event: "message_sent"})) == 1

    assert %{"data" => [%{"id" => ^id, "read_at" => nil}]} =
             json_response(get(recipient_conn, "/v1/mailbox/messages?unread=true"), 200)

    assert %{"data" => []} =
             json_response(get(bearer(conn, context.other_key), "/v1/mailbox/messages"), 200)

    assert json_response(put(sender_conn, "/v1/mailbox/messages/#{id}/read"), 404)
    assert json_response(put(writer, "/v1/mailbox/messages/#{id}/read"), 403)

    assert %{"read_at" => read_at} =
             json_response(put(recipient_conn, "/v1/mailbox/messages/#{id}/read"), 200)

    assert is_binary(read_at)

    assert %{"read_at" => ^read_at} =
             json_response(put(recipient_conn, "/v1/mailbox/messages/#{id}/read"), 200)

    assert length(all_enqueued(worker: NotifyParticipants, args: %{event: "message_read"})) == 1

    assert %{"data" => []} =
             json_response(get(recipient_conn, "/v1/mailbox/messages?unread=true"), 200)

    assert %{"data" => [%{"id" => ^id, "read_at" => ^read_at}]} =
             json_response(get(sender_conn, "/v1/mailbox/messages?folder=sent"), 200)

    assert {:ok, _phrase} = Mailbox.save_phrase(sender, phrase.id, "Updated text")
    assert :ok = Mailbox.retire_phrase(sender, phrase.id)
    assert %{"data" => active} = json_response(get(sender_conn, "/v1/mailbox/phrases"), 200)
    refute Enum.any?(active, &(&1["id"] == phrase.id))
    assert %{"id" => ^id} = json_response(post(writer, "/v1/mailbox/messages", attrs), 200)
    assert json_response(post(writer, "/v1/mailbox/messages", send_attrs(recipient, phrase)), 422)

    assert %{"data" => [%{"phrase_text" => "Thinking of you!"}]} =
             json_response(get(recipient_conn, "/v1/mailbox/messages"), 200)
  end

  test "cursor pagination keeps pages distinct and validates parameters", context do
    writer = bearer(context.conn, context.write_key)
    reader = bearer(context.conn, context.recipient_key)

    ids =
      for _ <- 1..3 do
        assert %{"id" => id} =
                 json_response(
                   post(
                     writer,
                     "/v1/mailbox/messages",
                     send_attrs(context.recipient, context.phrase)
                   ),
                   201
                 )

        id
      end

    assert %{"data" => [%{"id" => first}, %{"id" => second}], "next_cursor" => cursor} =
             json_response(get(reader, "/v1/mailbox/messages?limit=2"), 200)

    assert %{"data" => [%{"id" => third}], "next_cursor" => nil} =
             json_response(get(reader, "/v1/mailbox/messages?limit=2&cursor=#{cursor}"), 200)

    assert [third, second, first] == ids
    assert json_response(get(reader, "/v1/mailbox/messages?cursor=broken"), 422)
    assert json_response(get(reader, "/v1/mailbox/messages?folder=sent&unread=true"), 422)
  end

  test "realtime events go to the participant topics and still require a REST fetch", context do
    receiver = connect_key(context.recipient_key)
    sender = connect_key(context.sender_key)
    other = connect_key(context.other_key)
    writer = connect_key(context.write_key)

    recipient_topic = "mailbox:#{context.recipient.id}"
    sender_topic = "mailbox:#{context.sender.id}"
    other_topic = "mailbox:#{context.other.id}"

    assert {:error, %{reason: "forbidden"}} = join(other, recipient_topic)
    assert {:error, %{reason: "forbidden"}} = join(writer, sender_topic)
    {:ok, _, _} = subscribe_and_join(receiver, recipient_topic)
    {:ok, _, _} = subscribe_and_join(sender, sender_topic)
    {:ok, _, _} = subscribe_and_join(other, other_topic)

    assert {:ok, {:created, message}} =
             Mailbox.send_message(
               context.sender,
               stringify(send_attrs(context.recipient, context.phrase))
             )

    id = message.id
    assert :ok = perform_job(NotifyParticipants, %{message_id: id, event: "message_sent"})

    assert_receive %Phoenix.Socket.Broadcast{
      topic: ^recipient_topic,
      event: "message_sent",
      payload: %{message_id: ^id}
    }

    assert_receive %Phoenix.Socket.Broadcast{
      topic: ^sender_topic,
      event: "message_sent",
      payload: %{message_id: ^id}
    }

    refute_received %Phoenix.Socket.Broadcast{topic: ^other_topic}
    assert Repo.get!(Message, id).read_at == nil

    assert {:ok, _} = Mailbox.mark_read(context.recipient, id)
    assert :ok = perform_job(NotifyParticipants, %{message_id: id, event: "message_read"})
    assert_broadcast "message_read", %{message_id: ^id}
  end

  test "backoffice lists messages and only a superuser can manage phrases", context do
    conn = %{context.conn | remote_ip: {127, 0, 0, 95}}
    admin = login(conn, context.sender)
    regular = login(conn, context.recipient)

    assert html_response(get(recycle(regular), "/admin/mailbox"), 200) =~ "Inbox"
    assert html_response(get(recycle(regular), "/admin/mailbox?folder=sent"), 200) =~ "Sent"
    assert response(get(recycle(regular), "/admin/mailbox/phrases"), 403) == "Forbidden"

    assert response(post(recycle(regular), "/admin/mailbox/phrases", %{text: "No access"}), 403) ==
             "Forbidden"

    assert html_response(get(recycle(admin), "/admin/mailbox/phrases"), 200) =~ "Phrase catalog"

    assert redirected_to(
             post(recycle(admin), "/admin/mailbox/phrases", %{text: "Have a lovely day"})
           ) ==
             "/admin/mailbox/phrases"

    assert html_response(get(recycle(admin), "/admin/mailbox/phrases"), 200) =~
             "Have a lovely day"
  end

  defp key_for(user, preset \\ "read_write") do
    {:ok, {_key, token}} = Accounts.create_key(user, "mailbox", preset, "Mailbox test", "90")
    token
  end

  defp send_attrs(recipient, phrase) do
    %{recipient_id: recipient.id, phrase_id: phrase.id, client_message_id: Ecto.UUID.generate()}
  end

  defp bearer(conn, token),
    do:
      conn
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer " <> token)

  defp login(conn, user),
    do: post(conn, "/admin/login", %{username: user.username, password: @password})

  defp connect_key(token) do
    info = %{auth_token: token, peer_data: %{address: {10, 0, 0, 80}}}
    assert {:ok, socket} = Phoenix.ChannelTest.connect(DeviceSocket, %{}, connect_info: info)
    socket
  end

  defp stringify(attrs), do: Map.new(attrs, fn {key, value} -> {Atom.to_string(key), value} end)
end
