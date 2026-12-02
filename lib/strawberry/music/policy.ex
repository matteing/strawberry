defmodule Strawberry.Music.Policy do
  @moduledoc "Authorizes Music operations against the actor's effective key scopes."

  def allowed?(:access_write, %{scopes: scopes}) when is_list(scopes),
    do: "music:write" in scopes

  def allowed?({:rest, :history}, %{scopes: scopes}) when is_list(scopes),
    do: "music:read" in scopes

  def allowed?({:rest, action}, %{scopes: scopes})
      when action in [:snapshot, :current, :recent, :artwork, :ticket] and is_list(scopes),
      do: public_read?(scopes)

  def allowed?(operation, %{scopes: scopes})
      when operation in [:subscribe, :access_read, :app_channel] and is_list(scopes),
      do: public_read?(scopes)

  def allowed?(_, _), do: false

  defp public_read?(scopes), do: "music:read" in scopes or "music:public:read" in scopes
end
