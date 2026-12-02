defmodule StrawberryWeb.MusicFeedTest do
  use StrawberryWeb.ConnCase
  import Phoenix.ChannelTest
  alias Strawberry.{Accounts, Music, Repo}
  alias Strawberry.Music.{Listen, PublishSnapshot, Snapshot, Track}
  alias StrawberryWeb.MusicSocket

  setup do
    {:ok, admin} = Accounts.bootstrap_user(:superuser, "owner", "local-test-password")
    {:ok, {key, website}} = Accounts.create_key(admin, "music", "website", "Site", "90")
    {:ok, {_, owner}} = Accounts.create_key(admin, "music", "read_write", "Archive", "90")
    {:ok, {_, writer}} = Accounts.create_key(admin, "music", "write_only", "Writer", "90")
    %{admin: admin, key: key, website: website, owner: owner, writer: writer}
  end

  test "authenticate music reads, keep the website out of the private archive", ctx do
    for path <- ~w(current recent history bar-scene) do
      assert json_response(get(ctx.conn, "/v1/music/#{path}"), 401)
      assert json_response(get(bearer(ctx.writer), "/v1/music/#{path}"), 403)
    end

    assert %{"playback" => nil, "last_success_at" => nil, "revision" => 0} =
             json_response(get(bearer(ctx.website), "/v1/music/current"), 200)

    assert %{"tracks" => [], "unavailable" => true} =
             json_response(get(bearer(ctx.website), "/v1/music/recent"), 200)

    assert %{
             "recent" => %{"tracks" => [], "unavailable" => true},
             "current" => %{"playback" => nil}
           } =
             json_response(get(bearer(ctx.website), "/v1/music/snapshot?view=bar"), 200)

    assert json_response(get(bearer(ctx.website), "/v1/music/bar-scene"), 422)
    assert json_response(get(bearer(ctx.website), "/v1/music/bar-scene?track_id=missing"), 404)
    assert json_response(get(bearer(ctx.website), "/v1/music/history"), 403)
    assert json_response(post(bearer(ctx.writer), "/v1/music/socket-token"), 403)
  end

  test "recent data has a separate deadline, a bounded size and a public projection", ctx do
    now = DateTime.utc_now()
    account = %{Music.account(ctx.admin.id) | last_success_at: now, recent: %{"tracks" => []}}

    assert %{recent: %{unavailable: false, stale: false, tracks: []}} =
             Snapshot.build(account, now)

    tracks = for id <- 1..31, do: %{"id" => to_string(id), "private" => "excluded"}
    account = %{account | recent: %{"tracks" => tracks}}

    assert %{tracks: tracks, stale: false} =
             Snapshot.build(account, DateTime.add(now, 29999, :millisecond)).recent

    assert length(tracks) == 30
    assert hd(tracks) == %{"id" => "1"}

    assert %{stale: true, unavailable: false} =
             Snapshot.build(account, DateTime.add(now, 30)).recent

    assert %{unavailable: true, tracks: []} =
             Snapshot.build(account, DateTime.add(now, 300)).recent
  end

  test "archive pagination breaks timestamp ties, survives inserts and validates cursors", ctx do
    now = DateTime.utc_now()

    track =
      Repo.insert!(%Track{
        account_id: Music.account(ctx.admin.id).id,
        apple_id: "t",
        apple_type: "songs",
        metadata: %{"name" => "Archive song"}
      })

    listen = fn generation ->
      Repo.insert!(%Listen{
        account_id: Music.account(ctx.admin.id).id,
        track_id: track.id,
        generation: generation,
        observed_at: now
      }).id
    end

    [a, b, c] = Enum.map(1..3, listen)

    page = fn query ->
      json_response(get(bearer(ctx.owner), "/v1/music/history?" <> query), 200)
    end

    assert %{"data" => [%{"id" => ^c}, %{"id" => ^b}], "next_cursor" => cursor} = page.("limit=2")
    listen.(4)
    assert %{"data" => [%{"id" => ^a}], "next_cursor" => nil} = page.("limit=2&cursor=" <> cursor)

    for query <- ["cursor=oops", "limit=101", "limit[]=1"] do
      assert json_response(get(bearer(ctx.owner), "/v1/music/history?" <> query), 422)
    end

    admin = init_test_session(ctx.conn, %{session_token: Accounts.create_session(ctx.admin)})

    assert %{"next_cursor" => next} =
             json_response(get(admin, "/admin/api/music/history?limit=2"), 200)

    assert is_binary(next)
  end

  test "tickets can only open public music, expire, and follow parent revocation", ctx do
    %{"token" => ticket, "expires_in" => 120} =
      json_response(post(bearer(ctx.website), "/v1/music/socket-token"), 200)

    assert :error = connect_ticket(ctx.website)
    assert json_response(get(bearer(ticket), "/v1/music/history"), 401)
    assert {:ok, socket} = connect_ticket(ticket)
    refute MusicSocket.__channel__("mailbox:any")
    assert {:ok, %{current: %{playback: nil}}, _} = subscribe_and_join(socket, "music:public")

    expired =
      Phoenix.Token.sign(
        @endpoint,
        "strawberry:music:public:v1",
        {ctx.key.id, System.system_time(:millisecond) - 1}
      )

    assert :error = connect_ticket(expired)
    assert :ok = Accounts.revoke_key(ctx.admin, ctx.key.id)
    assert :error = connect_ticket(ticket)
  end

  test "keys, JamOS sessions and realtime tickets stay on their owner's feed", ctx do
    {:ok, other} = Accounts.bootstrap_user(:superuser, "second-listener", "local-test-password")
    {:ok, {_, token}} = Accounts.create_key(other, "music", "read_write", "Second device", "90")
    {:ok, actor} = Accounts.authenticate_key(token)
    {:ok, socket} = connect_ticket(MusicSocket.ticket(actor).token)
    {:ok, baseline, channel} = subscribe_and_join(socket, "music:public")
    assert baseline.recent.tracks == []

    account = Music.account(ctx.admin.id)

    {:ok, _} =
      Repo.transact(fn ->
        Music.update_account(Music.lock_account(account.id), %{
          last_success_at: DateTime.utc_now(),
          recent: %{"tracks" => [%{"name" => "Private track"}]}
        })
      end)

    assert :ok = PublishSnapshot.perform(%Oban.Job{args: %{"account_id" => account.id}})
    refute_push "snapshot", _, 60
    assert Process.alive?(channel.channel_pid)
    assert %{"tracks" => []} = json_response(get(bearer(token), "/v1/music/recent"), 200)

    assert %{"tracks" => [%{"name" => "Private track"}]} =
             json_response(get(bearer(ctx.website), "/v1/music/recent"), 200)

    other_session = init_test_session(ctx.conn, %{session_token: Accounts.create_session(other)})
    assert %{"recent" => []} = json_response(get(other_session, "/admin/api/monitor/music"), 200)
  end

  test "a committed update advances the channel, rejects older revisions and expires without another poll",
       ctx do
    %{"token" => ticket} = json_response(post(bearer(ctx.website), "/v1/music/socket-token"), 200)
    {:ok, socket} = connect_ticket(ticket)
    {:ok, baseline, channel} = subscribe_and_join(socket, "music:public")
    now = DateTime.utc_now()

    {:ok, _} =
      Repo.transact(fn ->
        Music.update_account(Music.lock_account(Music.account(ctx.admin.id).id), %{
          status: :healthy,
          last_success_at: now,
          recent: %{"tracks" => [%{"name" => "Song"}]},
          boot_id: Application.fetch_env!(:strawberry, :music_boot_id),
          estimated_started_at: now,
          playback_expires_at: DateTime.add(now, 400, :millisecond)
        })
      end)

    assert [%Oban.Job{} = job] =
             Repo.all(Oban.Job) |> Enum.filter(&(&1.worker == "Strawberry.Music.PublishSnapshot"))

    assert :ok = PublishSnapshot.perform(job)
    assert_push "snapshot", %{current: %{revision: 1, playback: %{track: %{"name" => "Song"}}}}
    send(channel.channel_pid, {:music_snapshot, baseline})
    refute_push "snapshot", %{current: %{revision: 0}}, 30

    assert_push "snapshot",
                %{current: %{revision: 1, playback: nil}, recent: %{tracks: [_]}},
                1000
  end

  test "the transport disconnects at ticket expiry even before joining a channel", ctx do
    {:ok, actor} = Accounts.authenticate_key(ctx.website)

    socket = %Phoenix.Socket{
      endpoint: @endpoint,
      handler: MusicSocket,
      assigns: %{actor: actor, expires: System.system_time(:millisecond) + 10}
    }

    {:ok, transport} = MusicSocket.init({%{}, socket})
    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"} = message, 500
    assert {:stop, {:shutdown, :disconnected}, _} = MusicSocket.handle_info(message, transport)
  end

  test "a public transport disconnects at the parent key deadline before ticket expiry", ctx do
    {:ok, actor} = Accounts.authenticate_key(ctx.website)
    %{token: ticket} = MusicSocket.ticket(actor)
    expires_at = DateTime.utc_now(:second) |> DateTime.add(2)
    Repo.update!(Ecto.Changeset.change(ctx.key, expires_at: expires_at))
    assert {:ok, socket} = connect_ticket(ticket)

    assert {:ok, transport} = MusicSocket.init({%{}, socket})
    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"} = message, 2_500
    assert {:stop, {:shutdown, :disconnected}, _} = MusicSocket.handle_info(message, transport)
    assert :error = connect_ticket(ticket)
  end

  test "a website ticket advertises the earlier parent key deadline", ctx do
    expires_at = DateTime.utc_now(:second) |> DateTime.add(60)
    Repo.update!(Ecto.Changeset.change(ctx.key, expires_at: expires_at))

    ticket = json_response(post(bearer(ctx.website), "/v1/music/socket-token"), 200)
    assert ticket["expires_at"] == DateTime.to_iso8601(expires_at)
    assert ticket["expires_in"] in 0..60
  end

  defp connect_ticket(token),
    do:
      Phoenix.ChannelTest.connect(MusicSocket, %{},
        connect_info: %{auth_token: token, peer_data: %{address: {10, 0, 0, 81}}}
      )

  defp bearer(token), do: build_conn() |> put_req_header("authorization", "Bearer " <> token)
end
