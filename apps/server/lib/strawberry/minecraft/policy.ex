defmodule Strawberry.Minecraft.Policy do
  @behaviour Bodyguard.Policy
  @behaviour Strawberry.Access

  @impl Strawberry.Access
  def operations, do: [:list, :read, :write]

  @impl Bodyguard.Policy
  def authorize(:list, %{scopes: scopes}, _) when is_list(scopes), do: "minecraft:list" in scopes

  def authorize(action, %{minecraft_server_id: id, scopes: scopes}, %{server_id: id})
      when is_binary(id) and is_list(scopes) and action in [:read, :write],
      do: "minecraft:#{action}" in scopes

  def authorize(:access_read, actor, target),
    do: authorize(:list, actor, target) or authorize(:read, actor, target)

  def authorize(:access_write, actor, target), do: authorize(:write, actor, target)
  def authorize(:app_channel, actor, target), do: authorize(:read, actor, target)
  def authorize(_, _, _), do: false
end
