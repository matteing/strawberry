defmodule StrawberryWeb.MailboxEventsController do
  use StrawberryWeb, :controller
  alias Strawberry.{Access, Accounts}
  alias StrawberryWeb.Endpoint

  def index(conn, _) do
    user = conn.assigns.actor
    token = get_session(conn, :session_token)
    topic = "mailbox:#{user.id}"
    session = Accounts.session_socket_id(token)
    Endpoint.subscribe(session)
    Endpoint.subscribe(topic)

    with true <- Access.allowed?(user, "mailbox", :app_channel),
         {_, deadline} <- Accounts.active_session(token) do
      conn
      |> put_resp_content_type("text/event-stream")
      |> send_chunked(200)
      |> stream(topic, session, deadline, "event: refresh\ndata: {}\n\n")
    else
      _ -> send_resp(conn, 401, "")
    end
  end

  defp stream(conn, topic, session, deadline, data) do
    remaining = DateTime.diff(deadline, DateTime.utc_now(), :millisecond)

    with true <- remaining > 0, {:ok, conn} <- chunk(conn, data) do
      receive do
        %Phoenix.Socket.Broadcast{topic: ^session, event: "disconnect"} ->
          conn

        %Phoenix.Socket.Broadcast{topic: ^topic} ->
          stream(conn, topic, session, deadline, "event: refresh\ndata: {}\n\n")
      after
        min(remaining, 15_000) -> stream(conn, topic, session, deadline, ": heartbeat\n\n")
      end
    else
      _ -> conn
    end
  end
end
