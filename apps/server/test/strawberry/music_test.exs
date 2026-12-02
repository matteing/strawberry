defmodule Strawberry.MusicTest do
  use StrawberryWeb.ConnCase
  use Oban.Testing, repo: Strawberry.Repo

  alias Strawberry.{Accounts, Music, Repo}
  alias Strawberry.Music.{AppleClient, Connection, Credentials, Playback, PollAccount}
  alias Strawberry.Music.Account

  @password "music-test-password"
  @origin "https://iot.test"

  setup do
    {:ok, admin} = Accounts.bootstrap_user(:superuser, "music-admin", @password)
    {:ok, other_admin} = Accounts.bootstrap_user(:superuser, "music-other", @password)

    key = :public_key.generate_key({:namedCurve, :secp256r1})
    pem = :public_key.pem_encode([:public_key.pem_entry_encode(:PrivateKeyInfo, key)])

    candidate = %{
      "team_id" => "TEAMTEST01",
      "key_id" => "KEYTEST001",
      "signing_key" => pem,
      "password" => @password
    }

    %{admin: admin, other_admin: other_admin, candidate: candidate}
  end

  test "signing key verification and authorization are atomic, scoped, encrypted, and replay-safe",
       context do
    reject(401)

    assert {:error, :developer_token_rejected} =
             Connection.replace_signing_key(context.admin, context.candidate)

    assert is_nil(owner_account().signing_key)

    accept([])
    assert {:ok, account} = Connection.replace_signing_key(context.admin, context.candidate)
    assert account.status == :needs_reauthorization
    assert account.signing_key != context.candidate["signing_key"]

    assert {:error, :incorrect_password} =
             Connection.replace_signing_key(context.admin, %{
               context.candidate
               | "password" => "wrong-password"
             })

    {:ok, superseded} = Connection.begin_authorization(context.admin, @origin)
    {:ok, attempt} = Connection.begin_authorization(context.admin, @origin)
    assert JOSE.JWT.peek_payload(attempt.developer_token).fields["origin"] == [@origin]

    assert {:error, :stale_attempt} =
             Connection.complete_authorization(context.admin, superseded.nonce, "grant")

    assert {:error, :stale_attempt} =
             Connection.complete_authorization(context.other_admin, attempt.nonce, "grant")

    reject(403)

    assert {:error, :user_authorization} =
             Connection.complete_authorization(context.admin, attempt.nonce, "rejected")

    assert is_nil(owner_account().user_token)
    assert all_enqueued(worker: PollAccount) == []

    accept([])
    assert :ok = Connection.complete_authorization(context.admin, attempt.nonce, "usable-grant")
    state = owner_account()
    assert state.status == :scheduled
    assert state.user_token != "usable-grant"
    assert {:ok, "usable-grant"} = Credentials.decrypt(:user_token, state.user_token)
    assert {:error, :credential_encryption} = Credentials.decrypt(:signing_key, state.user_token)

    assert :ok = Connection.complete_authorization(context.admin, attempt.nonce, "usable-grant")
    assert [%Oban.Job{id: job_id, args: args}] = all_enqueued(worker: PollAccount)
    assert state.pending_job_id == job_id
    assert args == %{"account_id" => state.id, "generation" => state.generation}

    {:ok, next_attempt} = Connection.begin_authorization(context.admin, @origin)
    reject(403)

    assert {:error, :user_authorization} =
             Connection.complete_authorization(context.admin, next_attempt.nonce, "bad-grant")

    assert owner_account().user_token == state.user_token
    assert owner_account().pending_job_id == state.pending_job_id
  end

  test "JamOS connection settings, sign-in and key rotation use the owner session", ctx do
    path = "/admin/api/music/connection"
    conn = init_test_session(ctx.conn, %{session_token: Accounts.create_session(ctx.admin)})
    assert response(get(ctx.conn, path), 401) == ""
    {:ok, reader} = Accounts.bootstrap_user(:regular, "sheet-reader", @password)
    regular = init_test_session(ctx.conn, %{session_token: Accounts.create_session(reader)})
    assert response(post(regular, path <> "/begin"), 403)
    assert %{"has_key" => false, "csrf" => _} = json_response(get(conn, path), 200)
    accept([])
    assert response(post(conn, path <> "/signing-key", ctx.candidate), 204) == ""

    %{"nonce" => nonce, "developer_token" => jwt} =
      json_response(post(conn, path <> "/begin"), 200)

    origin = Application.get_env(:strawberry, :jamos_origin, "https://my.matteing.com")
    assert JOSE.JWT.peek_payload(jwt).fields["origin"] == [origin]

    assert %{"status" => "scheduled"} =
             json_response(
               post(conn, path <> "/complete", %{nonce: nonce, music_user_token: "sheet-grant"}),
               200
             )

    assert %{"has_key" => true, "verified_at" => verified} = json_response(get(conn, path), 200)
    assert is_binary(verified)
  end

  @tag :tmp_dir
  test "the upload and reconnect routes require a superuser session", context do
    {:ok, regular} = Accounts.bootstrap_user(:regular, "music-reader", @password)
    conn = %{context.conn | remote_ip: {127, 0, 0, 94}}

    regular_conn = post(conn, "/admin/login", %{username: regular.username, password: @password})

    assert response(get(recycle(regular_conn), "/admin/music/connection"), 403) == "Forbidden"

    assert response(post(recycle(regular_conn), "/admin/music/connection/begin"), 403) ==
             "Forbidden"

    admin_conn =
      post(conn, "/admin/login", %{username: context.admin.username, password: @password})

    assert html_response(get(recycle(admin_conn), "/admin/music/connection"), 200) =~
             "Apple Music connection"

    assert html_response(get(recycle(admin_conn), "/admin/music/connection/signing-key"), 200) =~
             "Confirm your Strawberry password"

    key_path = Path.join(context.tmp_dir, "apple-test.p8")
    File.write!(key_path, context.candidate["signing_key"])

    upload = %Plug.Upload{
      path: key_path,
      filename: "apple-test.p8",
      content_type: "application/octet-stream"
    }

    fields = Map.put(context.candidate, "signing_key", upload)

    accept([])

    saved = post(recycle(admin_conn), "/admin/music/connection/signing-key", fields)
    assert redirected_to(saved) == "/admin/music/connection"

    connection = get(recycle(saved), "/admin/music/connection")
    page = html_response(connection, 200)
    document = LazyHTML.from_document(page)
    notice = LazyHTML.query(document, "#flash-info[role=status]")
    assert Enum.count(notice) == 1
    assert String.trim(LazyHTML.text(notice)) == "Apple verified the signing key."
    assert length(:binary.matches(page, "Apple verified the signing key.")) == 1

    reloaded = get(recycle(connection), "/admin/music/connection")
    refute html_response(reloaded, 200) =~ "Apple verified the signing key."

    assert page =~ "Connect Apple Music"
    refute page =~ "Confirm your Strawberry password"

    attempt = json_response(post(recycle(admin_conn), "/admin/music/connection/begin"), 200)
    assert %{"nonce" => nonce, "developer_token" => jwt} = attempt
    assert JOSE.JWT.peek_payload(jwt).fields["origin"] == [StrawberryWeb.Endpoint.url()]

    complete =
      post(recycle(admin_conn), "/admin/music/connection/complete", %{
        nonce: nonce,
        music_user_token: "browser-grant"
      })

    assert %{"status" => "scheduled"} = json_response(complete, 200)
    assert {:ok, "browser-grant"} = Credentials.decrypt(:user_token, owner_account().user_token)
  end

  test "two owners can connect concurrently and poll overlapping library IDs independently",
       ctx do
    owners = [ctx.admin, ctx.other_admin]

    attempts =
      for owner <- owners do
        accept([])
        {:ok, _} = Connection.replace_signing_key(owner, ctx.candidate)
        {:ok, attempt} = Connection.begin_authorization(owner, @origin)
        {owner, attempt}
      end

    for {owner, attempt} <- attempts do
      assert :ok = Connection.complete_authorization(owner, attempt.nonce, owner.username)
    end

    for id <- ["baseline", "shared-library-id"], owner <- owners do
      # The upstream library IDs overlap, but these tracks have owner-specific metadata.
      track = put_in(song(id), ["attributes", "name"], owner.username)

      Req.Test.stub(AppleClient, fn conn ->
        assert Plug.Conn.get_req_header(conn, "music-user-token") == [owner.username]
        Req.Test.json(conn, %{"data" => [track]})
      end)

      account = Music.account(owner.id)
      assert :ok = PollAccount.perform(Repo.get!(Oban.Job, account.pending_job_id))
    end

    for owner <- owners do
      account = Music.account(owner.id)
      assert [%{track: track}] = Music.history(account)
      assert track.metadata["name"] == owner.username
      assert Music.current_playback(account).track["name"] == owner.username
    end
  end

  test "the worker handles A → B → A, duplicate commits, and a transition across a short restart",
       context do
    connect_account(context)

    accept([song("a")])
    first_job = pending_job()
    assert :ok = PollAccount.perform(first_job)
    baseline = owner_account()
    assert baseline.recent["tracks"] |> hd() |> Map.get("id") == "a"
    assert baseline.estimated_started_at == nil
    assert Music.history(owner_account()) == []

    accept([song("a"), song("older")])
    assert :ok = PollAccount.perform(pending_job())
    assert Music.history(owner_account()) == []

    accept([song("b"), song("a")])
    transition_job = pending_job()
    assert :ok = PollAccount.perform(transition_job)
    state = owner_account()
    assert Music.current_playback(state).track["id"] == "b"
    assert DateTime.diff(state.next_due_at, state.last_success_at, :second) == 15
    assert [%{track: %{apple_id: "b"}}] = Music.history(owner_account())

    assert :ok = PollAccount.perform(transition_job)
    assert owner_account().pending_job_id == state.pending_job_id

    accept([song("a"), song("b")])
    assert :ok = PollAccount.perform(pending_job())

    assert [%{track: %{apple_id: "a"}}, %{track: %{apple_id: "b"}}] =
             Music.history(owner_account())

    update_account(boot_id: Ecto.UUID.generate())
    assert Music.current_playback(owner_account()).track["id"] == "a"
    accept([song("c")])
    assert :ok = PollAccount.perform(pending_job())
    assert Music.current_playback(owner_account()).track["id"] == "c"
    assert length(Music.history(owner_account())) == 3
  end

  test "recent tracks prefer catalog covers and fall back to available artwork", context do
    connect_account(context)
    library = %{"url" => "https://example.org/custom", "bgColor" => "111111"}
    album = %{"url" => "https://example.org/album", "bgColor" => "222222"}
    catalog = %{"url" => "https://example.org/catalog", "bgColor" => "333333"}

    tracks =
      for {id, type, album_art, catalog_art} <- [
            {"library", "library-songs", album, catalog},
            {"song", "songs", album, nil},
            {"upload", "library-songs", %{"url" => " "}, nil}
          ] do
        song(id)
        |> Map.put("type", type)
        |> put_in(["attributes", "artwork"], library)
        |> Map.put("relationships", %{
          "albums" => %{"data" => [%{"attributes" => %{"artwork" => album_art}}]},
          "catalog" => %{"data" => [%{"attributes" => %{"artwork" => catalog_art}}]}
        })
      end

    accept(tracks)
    assert :ok = PollAccount.perform(pending_job())

    assert Enum.map(owner_account().recent["tracks"], &{&1["artwork_url"], &1["artwork_color"]}) ==
             Enum.map([catalog, album, library], &{&1["url"], &1["bgColor"]})
  end

  test "malformed track rows and invalid JSON are diagnosed before retrying", context do
    connect_account(context)
    job = pending_job()
    accept([%{"type" => "songs", "attributes" => %{"artistName" => 123}}])
    assert {:error, {:track_schema, reason}} = PollAccount.perform(job)
    assert reason =~ "artistName"
    Req.Test.stub(AppleClient, fn conn -> Plug.Conn.send_resp(conn, 200, "{") end)
    assert {:error, {:track_schema, _}} = PollAccount.perform(job)
    assert Repo.get!(Music.DecoderCheck, "track_feed").failures == 1
    accept([])
    assert :ok = PollAccount.perform(job)
    assert Repo.get!(Music.DecoderCheck, "track_feed").failures == 0
  end

  test "the full Apple 401 retry sequence leaves time to record a failure", context do
    connect_account(context)
    job = %{pending_job() | attempt: 1}
    nominal_retry_budget = 4 * (2_000 + 4_000 + 12_000) + 1_750

    assert PollAccount.timeout(job) >= nominal_retry_budget + 10_000

    Req.Test.expect(AppleClient, 4, fn conn -> Plug.Conn.send_resp(conn, 401, "") end)
    assert {:error, :developer_token_rejected} = PollAccount.perform(job)

    assert %{status: :degraded, last_error: "developer_token_rejected", pending_job_id: id} =
             owner_account()

    assert id == job.id
  end

  test "transient failures, rate limits, and a revoked grant leave the previous snapshot available",
       context do
    connect_account(context)
    accept([song("a")])
    assert :ok = PollAccount.perform(pending_job())
    snapshot = owner_account().recent
    job = pending_job()

    Req.Test.stub(AppleClient, &Req.Test.transport_error(&1, :timeout))
    assert {:error, :upstream_timeout} = PollAccount.perform(%{job | attempt: 1})
    assert owner_account().status == :degraded
    assert owner_account().pending_job_id == job.id

    Req.Test.stub(AppleClient, fn conn ->
      conn |> Plug.Conn.put_resp_header("retry-after", "75") |> Plug.Conn.send_resp(429, "")
    end)

    assert {:snooze, 75} = PollAccount.perform(job)
    assert DateTime.diff(owner_account().next_due_at, DateTime.utc_now(), :second) >= 74

    reject(403)
    assert :ok = PollAccount.perform(job)
    assert owner_account().status == :needs_reauthorization
    assert owner_account().recent == snapshot
    assert owner_account().pending_job_id == nil
    assert {:ok, %{pending_job_id: nil}} = Music.repair_poll(owner_account().id)

    accept([])
    {:ok, attempt} = Connection.begin_authorization(context.admin, @origin)
    assert :ok = Connection.complete_authorization(context.admin, attempt.nonce, "replacement")
    assert :ok = PollAccount.perform(pending_job())
    assert owner_account().recent == %{"tracks" => []}
    assert :ok = PollAccount.perform(job)
    assert owner_account().status == :healthy
  end

  test "the repair job waits for cooldown and replaces a discarded job exactly once", context do
    connect_account(context)
    job = pending_job()

    reject(500)

    assert {:error, :upstream_unavailable} =
             PollAccount.perform(%{job | attempt: job.max_attempts})

    Repo.update!(Ecto.Changeset.change(job, state: "discarded"))
    state = owner_account()

    assert {:ok, %{pending_job_id: id}} = Music.repair_poll(owner_account().id)
    assert id == job.id

    now = DateTime.add(state.next_due_at, 1, :second)
    assert {:ok, repaired} = Music.repair_poll(owner_account().id, now)
    assert repaired.generation == state.generation + 1
    assert repaired.pending_job_id != job.id
    assert {:ok, again} = Music.repair_poll(owner_account().id, DateTime.add(now, 1, :second))
    assert again.pending_job_id == repaired.pending_job_id
    assert :ok = PollAccount.perform(job)
  end

  test "playback expires at track duration and a slow poll crossing the outage boundary establishes a baseline" do
    origin = ~U[2026-12-01 12:00:00.000000Z]
    boot = Ecto.UUID.generate()
    account = %Account{}
    head = %{"id" => "a", "type" => "songs", "duration_ms" => 30_000}

    {baseline, nil} = Playback.observe(account, head, origin, origin, boot)
    account = struct(account, Map.put(baseline, :last_success_at, origin))
    observed_at = DateTime.add(origin, 15, :second)
    second = %{head | "id" => "b"}
    {active, ^second} = Playback.observe(account, second, observed_at, observed_at, boot)
    account = struct(account, Map.put(active, :last_success_at, observed_at))

    assert active.estimated_started_at == DateTime.add(origin, 7500, :millisecond)
    assert Playback.current?(account, DateTime.add(origin, 37_499, :millisecond))
    refute Playback.current?(account, DateTime.add(origin, 37_500, :millisecond))

    {expired, nil} =
      Playback.observe(
        account,
        second,
        DateTime.add(origin, 45, :second),
        DateTime.add(origin, 45, :second),
        boot
      )

    assert expired.estimated_started_at == nil

    {after_gap, nil} =
      Playback.observe(
        account,
        %{head | "id" => "c"},
        DateTime.add(origin, 58, :second),
        DateTime.add(origin, 60, :second),
        boot
      )

    assert after_gap.head_key == "songs:c"
    assert after_gap.estimated_started_at == nil
  end

  test "a short restart preserves progress, recognizes a natural ending, and cannot revive an expired track" do
    origin = ~U[2026-12-01 12:00:00.000000Z]
    old = Ecto.UUID.generate()
    new = Ecto.UUID.generate()
    head = %{"type" => "songs", "id" => "a", "duration_ms" => 60_000}

    account = %Account{
      boot_id: old,
      head_key: "songs:a",
      last_success_at: DateTime.add(origin, 40),
      estimated_started_at: origin,
      playback_duration_ms: 60_000,
      playback_expires_at: DateTime.add(origin, 60)
    }

    at = DateTime.add(origin, 55)
    {renewed, nil} = Playback.observe(account, head, at, at, new)
    assert renewed.estimated_started_at == origin
    assert renewed.boot_id == new
    at = DateTime.add(origin, 65)
    {expired, nil} = Playback.observe(account, head, at, at, new)
    assert expired.estimated_started_at == nil
    next = %{head | "id" => "b"}
    {changed, ^next} = Playback.observe(account, next, at, at, new)
    assert changed.estimated_started_at == DateTime.add(origin, 60)
    {reset, nil} = Playback.observe(%{account | boot_id: nil}, next, at, at, new)
    assert reset.estimated_started_at == nil
  end

  test "a healthy poll renews a durationless estimate to the new heartbeat deadline" do
    start = ~U[2026-12-01 12:00:00.000000Z]
    boot = Ecto.UUID.generate()
    head = %{"id" => "a", "type" => "songs"}
    account = %Account{boot_id: boot, last_success_at: start}
    {estimate, ^head} = Playback.observe(account, head, start, start, boot)
    account = struct(account, estimate)
    again = DateTime.add(start, 30)
    {renewed, nil} = Playback.observe(account, head, again, again, boot)
    assert renewed.estimated_started_at == start
    assert renewed.playback_expires_at == DateTime.add(again, 45)
  end

  defp owner_account, do: Music.account(Repo.get_by!(Accounts.User, username: "music-admin").id)

  defp pending_job, do: Repo.get!(Oban.Job, owner_account().pending_job_id)

  test "an intermittent developer-token rejection retries the same grant and keeps polling",
       context do
    connect_account(context)
    job = pending_job()
    {:ok, responses} = Agent.start_link(fn -> [] end)

    Req.Test.stub(AppleClient, fn conn ->
      headers = Map.take(Map.new(conn.req_headers), ["authorization", "music-user-token"])

      case Agent.get_and_update(responses, fn seen -> {seen, [headers | seen]} end) do
        [] -> Plug.Conn.send_resp(conn, 401, "")
        [^headers] -> Req.Test.json(conn, %{"data" => [song("a")]})
      end
    end)

    assert :ok = PollAccount.perform(job)
    assert owner_account().status == :healthy

    reject(401)
    assert {:error, :developer_token_rejected} = PollAccount.perform(pending_job())
    account = owner_account()
    assert account.status == :degraded
    assert account.user_token
    assert account.pending_job_id
  end

  defp connect_account(context) do
    accept([])
    {:ok, _} = Connection.replace_signing_key(context.admin, context.candidate)
    {:ok, attempt} = Connection.begin_authorization(context.admin, @origin)
    :ok = Connection.complete_authorization(context.admin, attempt.nonce, "usable-grant")
  end

  defp accept(tracks) do
    Req.Test.stub(AppleClient, fn conn ->
      case conn.request_path do
        "/v1/test" ->
          assert ["Bearer " <> jwt] = Plug.Conn.get_req_header(conn, "authorization")
          claims = JOSE.JWT.peek_payload(jwt).fields
          refute Map.has_key?(claims, "origin")
          assert claims["exp"] - claims["iat"] == 600
          Plug.Conn.send_resp(conn, 200, "")

        "/v1/me/recent/played/tracks" ->
          assert [_] = Plug.Conn.get_req_header(conn, "music-user-token")
          Req.Test.json(conn, %{"data" => tracks})
      end
    end)
  end

  defp reject(status) do
    Req.Test.stub(AppleClient, fn conn -> Plug.Conn.send_resp(conn, status, "") end)
  end

  defp song(id) do
    %{
      "id" => id,
      "type" => "songs",
      "attributes" => %{
        "name" => "Track #{id}",
        "artistName" => "Artist",
        "durationInMillis" => 180_000
      }
    }
  end

  defp update_account(attrs), do: Repo.update!(Ecto.Changeset.change(owner_account(), attrs))
end
