defmodule Strawberry.Music do
  import Ecto.Query

  alias Strawberry.Music.{Account, Listen, Playback, PollAccount, Track}
  alias Strawberry.Repo

  @account_id 1
  @polling_statuses [:scheduled, :healthy, :degraded]
  @runnable_states ~w(available scheduled executing retryable suspended)

  def account, do: Repo.get!(Account, @account_id)

  def history(limit \\ 25) do
    Repo.all(
      from listen in Listen,
        where: listen.account_id == @account_id,
        order_by: [desc: listen.observed_at, desc: listen.id],
        limit: ^limit,
        preload: [:track]
    )
  end

  def current_playback(account, now \\ DateTime.utc_now()) do
    if account.status in @polling_statuses and Playback.current?(account, now, boot_id()) do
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
      {playback, listen} =
        Playback.observe(account, List.first(tracks), started_at, finished_at, boot_id())

      changes =
        Map.merge(playback, %{
          status: :healthy,
          recent: %{"tracks" => tracks},
          last_success_at: started_at,
          last_error: nil,
          revision: account.revision + 1
        })

      with :ok <- store_listen(account, listen, finished_at) do
        schedule_poll(account, changes, next_poll_at(started_at, finished_at))
      end
    end)
  end

  def poll_failed(job, reason, next_due_at) do
    with_current_poll(job, fn account ->
      update_account(account, %{
        status: :degraded,
        last_error: Atom.to_string(reason),
        next_due_at: next_due_at
      })
    end)
  end

  def pause_poll(job, status, reason) do
    with_current_poll(job, fn account ->
      changes = %{
        status: status,
        last_error: Atom.to_string(reason),
        pending_job_id: nil,
        next_due_at: nil,
        boot_id: nil,
        head_key: nil,
        revision: account.revision + 1
      }

      update_account(account, Map.merge(changes, Playback.clear()))
    end)
  end

  def repair_poll(now \\ DateTime.utc_now()) do
    Repo.transact(fn ->
      account = lock_account()
      job = if account.pending_job_id, do: Repo.get(Oban.Job, account.pending_job_id)

      if account.status in @polling_statuses and due?(account, now) and not runnable?(job) do
        schedule_poll(account, %{status: :degraded}, now)
      else
        {:ok, account}
      end
    end)
  end

  @doc false
  def lock_account,
    do: Repo.one!(from account in Account, where: account.id == @account_id, lock: "FOR UPDATE")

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
      account = lock_account()

      if account.id == id and account.generation == generation and
           account.pending_job_id == job_id and account.status in @polling_statuses do
        operation.(account)
      else
        {:error, :obsolete}
      end
    end)
  end

  defp store_listen(_account, nil, _observed_at), do: :ok

  defp store_listen(account, track, observed_at) do
    catalog_track = %Track{apple_id: track["id"], apple_type: track["type"], metadata: track}

    with {:ok, track} <-
           Repo.insert(catalog_track,
             conflict_target: [:apple_type, :apple_id],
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
  defp update_account(account, attrs), do: Repo.update(Ecto.Changeset.change(account, attrs))
end
