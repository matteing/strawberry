defmodule StrawberryWeb.BrowserMonitorController do
  use StrawberryWeb, :controller
  alias Strawberry.{Minecraft, Muni, Music, Repo}
  alias Strawberry.Minecraft.LiveState

  plug :require_operator

  defp require_operator(%{assigns: %{actor: %{role: :superuser}}} = conn, _opts),
    do: put_resp_header(conn, "cache-control", "no-store")

  defp require_operator(conn, _opts), do: conn |> send_resp(403, "") |> halt()

  def music(conn, _) do
    account = Music.account(conn.assigns.actor.id)
    data = Music.Snapshot.build(account)

    json(conn, %{
      status: account.status,
      current: get_in(data, [:current, :playback, :track]),
      recent: data.recent.tracks
    })
  end

  def muni(conn, _) do
    boards =
      for commute <- Muni.commutes(conn.assigns.actor) do
        board = Muni.Feed.snapshot(commute)

        %{
          label: board.label,
          legs:
            Enum.map(board.legs, &Map.take(&1, [:route, :direction, :stop, :status, :arrivals]))
        }
      end

    json(conn, %{boards: Enum.sort_by(boards, &(&1.label != "To work"))})
  end

  def minecraft(conn, _) do
    servers =
      for server <- Minecraft.servers(conn.assigns.actor) do
        state = LiveState.read(server.id)

        %{
          id: server.id,
          name: server.name,
          status: state.status,
          received_at: state.received_at,
          stats: state.snapshot && Map.take(state.snapshot, ~w(online capacity tps world_time))
        }
      end

    json(conn, %{servers: servers})
  end

  def tasks(conn, _) do
    # Only expose operational metadata. Job arguments and error payloads may contain user data.
    %{rows: jobs} =
      Repo.query!("""
      SELECT id, worker, queue, state::text, attempt,
             greatest(inserted_at, attempted_at, completed_at, discarded_at, cancelled_at) AS touched
      FROM oban_jobs ORDER BY touched DESC, id DESC LIMIT 30
      """)

    %{rows: queues} =
      Repo.query!(
        "SELECT queue, state::text, count(*) FROM oban_jobs GROUP BY queue, state ORDER BY queue, state"
      )

    %{rows: minutes} =
      Repo.query!("""
      WITH minutes AS (
        SELECT generate_series(date_trunc('minute', timezone('UTC', now())) - interval '11 minutes',
                               date_trunc('minute', timezone('UTC', now())), interval '1 minute') AS t
      )
      SELECT count(j.id) FROM minutes m LEFT JOIN oban_jobs j
        ON j.completed_at >= m.t AND j.completed_at < m.t + interval '1 minute'
      GROUP BY m.t ORDER BY m.t
      """)

    json(conn, %{
      jobs:
        for(
          [id, worker, queue, state, attempt, stamp] <- jobs,
          do: %{
            id: to_string(id),
            worker: worker,
            queue: queue,
            state: state,
            attempt: attempt,
            at: DateTime.from_naive!(stamp, "Etc/UTC")
          }
        ),
      queues:
        for([queue, state, count] <- queues, do: %{queue: queue, state: state, count: count}),
      minutes: List.flatten(minutes)
    })
  end
end
