defmodule Strawberry.Music.Policy do
  @behaviour Bodyguard.Policy
  @behaviour Strawberry.Access

  @public [:snapshot, :bar_scene, :current, :recent, :artwork, :ticket]
  @impl Strawberry.Access
  def operations, do: [:snapshot, :bar_scene, :current, :recent, :artwork, :history, :ticket]

  @impl Bodyguard.Policy
  def authorize(action, %{scopes: scopes}, _) when is_list(scopes) do
    case action do
      :access_write ->
        "music:write" in scopes

      :history ->
        "music:read" in scopes

      action when action in @public or action in [:subscribe, :access_read, :app_channel] ->
        "music:read" in scopes or "music:public:read" in scopes

      _ ->
        false
    end
  end

  def authorize(_, _, _), do: false
end
