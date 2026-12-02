defmodule Strawberry.Music.PollAccount do
  use Oban.Worker, queue: :music_poll, max_attempts: 5

  alias Strawberry.Music
  alias Strawberry.Music.{AppleClient, Connection, Credentials}

  @impl Oban.Worker
  def perform(job) do
    started_at = DateTime.utc_now()

    with {:ok, account} <- Music.start_poll(job, started_at),
         {:ok, signing_key} <- Connection.signing_key(account),
         {:ok, user_token} <- Credentials.decrypt(:user_token, account.user_token),
         {:ok, tracks} <- AppleClient.recent_tracks(signing_key, user_token) do
      finish(Music.record_poll(job, tracks, started_at, DateTime.utc_now()), :ok)
    else
      {:error, :obsolete} -> :ok
      {:error, reason} -> handle_failure(job, reason)
    end
  end

  @impl Oban.Worker
  def timeout(_job), do: 20_000

  @impl Oban.Worker
  def backoff(job),
    do:
      min(5 * Integer.pow(2, min(max(job.attempt - 1, 0), 3)), 30) +
        :erlang.phash2({job.id, job.attempt}, 3)

  defp handle_failure(job, {:rate_limited, seconds}) do
    due_at = DateTime.add(DateTime.utc_now(), seconds, :second)
    finish(Music.poll_failed(job, :rate_limited, due_at), {:snooze, seconds})
  end

  defp handle_failure(job, :user_authorization) do
    finish(Music.pause_poll(job, :needs_reauthorization, :user_authorization), :ok)
  end

  defp handle_failure(job, :signing_key) do
    finish(Music.pause_poll(job, :signing_key_error, :signing_key), :ok)
  end

  defp handle_failure(job, :credential_encryption) do
    finish(Music.pause_poll(job, :configuration_error, :credential_encryption), :ok)
  end

  defp handle_failure(job, reason)
       when reason in [
              :developer_token_rejected,
              :upstream_timeout,
              :upstream_unavailable,
              :invalid_response
            ] do
    delay = if job.attempt >= job.max_attempts, do: 60, else: backoff(job)
    due_at = DateTime.add(DateTime.utc_now(), delay, :second)
    finish(Music.poll_failed(job, reason, due_at), {:error, reason})
  end

  defp handle_failure(_job, _reason), do: {:error, :poll_failed}

  defp finish({:ok, _account}, outcome), do: outcome
  defp finish({:error, :obsolete}, _outcome), do: :ok
  defp finish({:error, _reason}, _outcome), do: {:error, :poll_commit_failed}
end
