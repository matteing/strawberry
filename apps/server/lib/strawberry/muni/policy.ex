defmodule Strawberry.Muni.Policy do
  @behaviour Bodyguard.Policy
  @behaviour Strawberry.Access
  import Ecto.Query
  alias Strawberry.{Repo, Muni}
  @impl Strawberry.Access
  def operations, do: [:list, :arrivals]
  @impl Bodyguard.Policy
  def authorize(action, %{scopes: scopes} = actor, target)
      when action in [:list, :access_read, :arrivals] do
    "muni:read" in scopes and (action != :arrivals or granted?(actor, target))
  end

  def authorize(_, _, _), do: false

  defp granted?(actor, %{commute_id: id}),
    do: Repo.exists?(from c in Muni.readable(actor), where: c.id == ^id)

  defp granted?(actor, _), do: Repo.exists?(Muni.readable(actor))
end
