defmodule Strawberry.Access do
  @moduledoc """
  Dispatches API authorization to the policy registered by the app.
  Callers supply an authenticated actor and, for bound operations, the target.
  The operations callback lists discoverable REST actions in presentation order.
  """
  alias Strawberry.Apps

  @callback operations() :: [atom()]

  def allowed?(actor, app_id, action, target \\ %{}) do
    case Apps.fetch(app_id) do
      nil -> false
      app -> permit?(actor, app, action, target)
    end
  end

  defp permit?(actor, app, action, :key_binding),
    do: permit?(actor, app, action, bound_target(actor, app))

  defp permit?(actor, app, action, target),
    do: Bodyguard.permit?(app.policy, action, actor, target)

  defp bound_target(actor, %{binding: field}), do: %{server_id: Map.fetch!(actor, field)}
  defp bound_target(_, _), do: %{}

  def capabilities(actor, app) do
    target = bound_target(actor, app)

    operations =
      Enum.filter(app.policy.operations(), &permit?(actor, app, &1, target))

    %{app: app.id, operations: operations, server_id: target[:server_id]}
  end
end
