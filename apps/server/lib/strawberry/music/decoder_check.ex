defmodule Strawberry.Music.DecoderCheck do
  @moduledoc "The current outcome of each Apple Music decoder, shared by requests and Oban."
  use Ecto.Schema
  import Ecto.Query
  alias Strawberry.Repo

  @primary_key {:name, :string, autogenerate: false}
  schema "music_decoder_checks" do
    field :failures, :integer, default: 0
    field :reason, :string
    field :first_failed_at, :utc_datetime_usec
    field :last_failed_at, :utc_datetime_usec
    field :last_success_at, :utc_datetime_usec
    field :notice_id, Ecto.UUID
    field :last_probe_hour, :integer
    field :last_failed_job, :integer
  end

  def all, do: Repo.all(from c in __MODULE__, order_by: c.name)

  def record(observations, source \\ :request) do
    Repo.transact(fn ->
      # Lock in the same order across the hourly probe and concurrent website requests.
      for {name, outcome} <- Enum.sort(observations) do
        name = to_string(name)
        Repo.insert_all(__MODULE__, [%{name: name}], on_conflict: :nothing)
        check = Repo.one!(from c in __MODULE__, where: c.name == ^name, lock: "FOR UPDATE")

        unless duplicate?(check, source, outcome) do
          changes = outcome_changes(check, outcome, DateTime.utc_now())

          check
          |> Ecto.Changeset.change(Map.merge(changes, source_fields(source, outcome)))
          |> Repo.update!()
        end
      end

      {:ok, :recorded}
    end)
  end

  defp duplicate?(%{last_probe_hour: prior}, {:probe, hour}, _),
    do: is_integer(prior) and prior >= hour

  defp duplicate?(%{last_failed_job: id}, {:poll, id}, {:error, _}), do: true
  defp duplicate?(_, _, _), do: false

  defp source_fields({:probe, hour}, _), do: %{last_probe_hour: hour}
  defp source_fields({:poll, id}, {:error, _}), do: %{last_failed_job: id}
  defp source_fields(_, _), do: %{}

  defp outcome_changes(_check, :ok, now) do
    %{failures: 0, reason: nil, first_failed_at: nil, last_success_at: now, notice_id: nil}
  end

  defp outcome_changes(check, {:error, reason}, now) do
    same? = check.reason == reason
    count = if same?, do: check.failures + 1, else: 1
    # A single reference album can lose its animation legitimately.
    alert? = count >= 3 and check.name != "primary_reference"

    %{
      failures: count,
      reason: reason,
      first_failed_at: if(same?, do: check.first_failed_at, else: now),
      last_failed_at: now,
      notice_id: check.notice_id || if(alert?, do: Ecto.UUID.generate())
    }
  end
end
