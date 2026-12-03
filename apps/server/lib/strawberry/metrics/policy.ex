defmodule Strawberry.Metrics.Policy do
  @behaviour Bodyguard.Policy
  @behaviour Strawberry.Access
  def operations, do: [:read, :report]

  def authorize(action, %{metric_host_id: id, scopes: scopes}, _) when is_binary(id) do
    case action do
      a when a in [:read, :access_read] -> "metrics:read" in scopes
      a when a in [:report, :access_write] -> "metrics:write" in scopes
      _ -> false
    end
  end

  def authorize(_, _, _), do: false
end
