defmodule Strawberry.Music do
  import Ecto.Query

  alias Strawberry.Music.{
    Account,
    DecoderCheck,
    Listen,
    Playback,
    PollAccount,
    PublishSnapshot,
    Snapshot,
    Track
  }

  alias Strawberry.Repo

  @polling_statuses [:scheduled, :healthy, :degraded]
  @runnable_states ~w(available scheduled executing retryable suspended)

  def account(owner_id) do
    Repo.get_by(Account, owner_id: owner_id) || create_account(owner_id)
  end

  defp create_account(owner_id) do
    Repo.insert!(%Account{owner_id: owner_id}, on_conflict: :nothing, conflict_target: :owner_id)
    Repo.get_by!(Account, owner_id: owner_id)
  end

  def topic(owner_id), do: "music:snapshots:" <> owner_id

  def history(%Account{id: id}, limit \\ 25) do
    Repo.all(
      from listen in Listen,
        where: listen.account_id == ^id,
        order_by: [desc: listen.observed_at, desc: listen.id],
        limit: ^limit,
        preload: [:track]
    )
  end

  def history_page(_account, %{"limit" => limit}) when not is_binary(limit),
    do: {:error, :invalid_input}

  def history_page(%Account{id: id}, params) do
    with {limit, ""} when limit in 1..100 <- Integer.parse(params["limit"] || "25"),
         {:ok, cursor} <- history_cursor(params["cursor"]) do
      query =
        from l in Listen,
          where: l.account_id == ^id,
          order_by: [desc: l.observed_at, desc: l.id],
          preload: [:track],
          limit: ^(limit + 1)

      query =
        case cursor do
          nil ->
            query

          {at, id} ->
            from l in query, where: l.observed_at < ^at or (l.observed_at == ^at and l.id < ^id)
        end

      {rows, extra} = Enum.split(Repo.all(query), limit)

      next_cursor =
        if extra != [] do
          last = List.last(rows)
          Base.url_encode64("#{DateTime.to_iso8601(last.observed_at)}|#{last.id}", padding: false)
        end

      {:ok,
       %{
         data:
           Enum.map(
             rows,
             &%{id: &1.id, observed_at: &1.observed_at, track: Snapshot.track(&1.track.metadata)}
           ),
         next_cursor: next_cursor
       }}
    else
      _ -> {:error, :invalid_input}
    end
  end

  defp history_cursor(nil), do: {:ok, nil}

  defp history_cursor(encoded) when is_binary(encoded) and byte_size(encoded) <= 100 do
    with {:ok, raw} <- Base.url_decode64(encoded, padding: false),
         [time, number] <- String.split(raw, "|"),
         {:ok, at, 0} <- DateTime.from_iso8601(time),
         {id, ""} when id in 1..9_223_372_036_854_775_807 <- Integer.parse(number) do
      {:ok, {at, id}}
    else
      _ -> :error
    end
  end

  defp history_cursor(_), do: :error

  def current_playback(account, now \\ DateTime.utc_now()) do
    if account.status in @polling_statuses and Playback.current?(account, now) do
      %{
        track: List.first(account.recent["tracks"]),
        estimated_started_at: account.estimated_started_at,
        expires_at: account.playback_expires_at
      }
    end
  end

  def start_poll(job, started_at) do
    with_current_poll(job, fn account ->
      update_account(account, %{last_attempt_at: started_at})
    end)
  end

  def record_poll(job, tracks, started_at, finished_at) do
    with_current_poll(job, fn account ->
      DecoderCheck.record(%{track_feed: :ok}, {:poll, job.id})

      {playback, listen} =
        Playback.observe(account, List.first(tracks), started_at, finished_at, boot_id())

      changes =
        Map.merge(playback, %{
          status: :healthy,
          recent: %{"tracks" => tracks},
          last_success_at: started_at,
          last_error: nil
        })

      # The listen belongs to the completing generation. Commit it with the successor poll.
      with :ok <- store_listen(account, listen, finished_at) do
        schedule_poll(account, changes, next_poll_at(started_at, finished_at))
      end
    end)
  end

  def poll_failed(job, reason, next_due_at) do
    with_current_poll(job, fn account ->
      error =
        case reason do
          {:track_schema, detail} ->
            DecoderCheck.record(%{track_feed: {:error, detail}}, {:poll, job.id})
            :invalid_response

          other ->
            other
        end

      update_account(account, %{
        status: :degraded,
        last_error: Atom.to_string(error),
        next_due_at: next_due_at
      })
    end)
  end

  def retry_rejected_grant(job) do
    with_current_poll(job, fn account ->
      if account.last_error == "checking_user_authorization" do
        pause_account(account, :needs_reauthorization, :user_authorization)
      else
        # A new generation makes replaying the failed job harmless during the cooldown.
        schedule_poll(
          account,
          %{status: :degraded, last_error: "checking_user_authorization"},
          DateTime.add(DateTime.utc_now(), 60, :second)
        )
      end
    end)
  end

  def pause_poll(job, status, reason) do
    with_current_poll(job, &pause_account(&1, status, reason))
  end

  defp pause_account(account, status, reason) do
    changes = %{
      status: status,
      last_error: Atom.to_string(reason),
      pending_job_id: nil,
      next_due_at: nil,
      boot_id: nil,
      head_key: nil
    }

    update_account(account, Map.merge(changes, Playback.clear()))
  end

  # Called in the access-change transaction. In-flight workers check this generation
  # again before committing and a future reconnect must obtain a fresh grant.
  def suspend_owner(owner_id) do
    Repo.update_all(from(a in Account, where: a.owner_id == ^owner_id),
      set: [
        status: :needs_reauthorization,
        user_token: nil,
        authorization_digest: nil,
        pending_job_id: nil,
        next_due_at: nil,
        verified_at: nil
      ],
      inc: [generation: 1, credential_revision: 1, revision: 1]
    )
  end

  def repair_poll(id, now \\ DateTime.utc_now()) do
    Repo.transact(fn ->
      account = lock_account(id)
      job = if account && account.pending_job_id, do: Repo.get(Oban.Job, account.pending_job_id)

      if account &&
           (account.status in @polling_statuses and due?(account, now) and not runnable?(job)) do
        schedule_poll(account, %{status: :degraded}, now)
      else
        {:ok, account}
      end
    end)
  end

  # Acquire inside Repo.transact/1 so the row stays locked through the caller's writes.
  @doc false
  def lock_account(id),
    do:
      Repo.one(
        from account in Account,
          join: owner in Strawberry.Accounts.User,
          on: owner.id == account.owner_id,
          where: account.id == ^id and owner.enabled and owner.role == :superuser,
          lock: fragment("FOR UPDATE OF ?", account)
      )

  # Requires the account row lock and its enclosing transaction so the job and account
  # advance to the next generation together.
  @doc false
  def schedule_poll(account, changes, due_at) do
    generation = account.generation + 1
    args = %{account_id: account.id, generation: generation}

    with {:ok, job} <- Oban.insert(PollAccount.new(args, scheduled_at: due_at)) do
      update_account(
        account,
        Map.merge(changes, %{generation: generation, pending_job_id: job.id, next_due_at: due_at})
      )
    end
  end

  defp with_current_poll(
         %Oban.Job{id: job_id, args: %{"account_id" => id, "generation" => generation}},
         operation
       ) do
    Repo.transact(fn ->
      account = lock_account(id)

      # The Apple request runs outside this lock. A reconnect or repair can replace the
      # pending job in the meantime, so check again before accepting any outcome.
      if not is_nil(account) and account.generation == generation and
           account.pending_job_id == job_id and account.status in @polling_statuses do
        operation.(account)
      else
        {:error, :obsolete}
      end
    end)
  end

  defp store_listen(_account, nil, _observed_at), do: :ok

  defp store_listen(account, track, observed_at) do
    catalog_track = %Track{
      account_id: account.id,
      apple_id: track["id"],
      apple_type: track["type"],
      metadata: track
    }

    with {:ok, track} <-
           Repo.insert(catalog_track,
             conflict_target: [:account_id, :apple_type, :apple_id],
             on_conflict: {:replace, [:metadata]},
             returning: true
           ),
         {:ok, _listen} <-
           Repo.insert(%Listen{
             account_id: account.id,
             track_id: track.id,
             generation: account.generation,
             observed_at: observed_at
           }) do
      :ok
    end
  end

  defp next_poll_at(started_at, finished_at) do
    interval = Application.fetch_env!(:strawberry, :music_poll_interval_seconds)
    scheduled = DateTime.add(started_at, interval, :second)

    if DateTime.compare(scheduled, finished_at) == :gt,
      do: scheduled,
      else: DateTime.add(finished_at, interval, :second)
  end

  defp due?(%{next_due_at: nil}, _now), do: true
  defp due?(%{next_due_at: next_due_at}, now), do: DateTime.compare(next_due_at, now) != :gt
  defp runnable?(nil), do: false
  defp runnable?(job), do: job.state in @runnable_states

  defp boot_id, do: Application.fetch_env!(:strawberry, :music_boot_id)

  # Requires the account row lock to assign the next revision and the enclosing
  # transaction to commit any snapshot job with the account update.
  @doc false
  def update_account(account, attrs) do
    changes = Ecto.Changeset.change(account, attrs)

    public_fields = [
      :status,
      :last_success_at,
      :recent,
      :estimated_started_at,
      :playback_expires_at
    ]

    publish? = Enum.any?(public_fields, &Map.has_key?(changes.changes, &1))

    if publish? do
      with {:ok, updated} <-
             Repo.update(Ecto.Changeset.put_change(changes, :revision, account.revision + 1)),
           {:ok, _job} <- Oban.insert(PublishSnapshot.new(%{account_id: account.id})) do
        {:ok, updated}
      end
    else
      Repo.update(changes)
    end
  end
end
