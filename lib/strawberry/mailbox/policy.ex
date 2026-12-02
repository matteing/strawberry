defmodule Strawberry.Mailbox.Policy do
  @behaviour Bodyguard.Policy
  @behaviour Strawberry.Access
  alias Strawberry.Accounts.User

  @reads [:recipients, :phrases, :list, :show, :access_read, :app_channel]
  @writes [:send, :access_write]

  @impl Strawberry.Access
  def operations, do: [:recipients, :phrases, :list, :show, :send, :mark_read]

  @impl Bodyguard.Policy
  def authorize(:subscribe, %{user_id: id} = actor, %{user_id: id}),
    do: authorize(:app_channel, actor, %{})

  def authorize(action, %User{enabled: true}, _)
      when action in @reads or action in @writes or action == :mark_read,
      do: true

  def authorize(action, %{user_id: id, scopes: scopes}, _)
      when is_binary(id) and is_list(scopes) do
    case action do
      action when action in @reads -> "mailbox:read" in scopes
      action when action in @writes -> "mailbox:write" in scopes
      :mark_read -> "mailbox:read" in scopes and "mailbox:write" in scopes
      _ -> false
    end
  end

  def authorize(_, _, _), do: false
end
