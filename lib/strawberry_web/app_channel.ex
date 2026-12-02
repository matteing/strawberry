defmodule StrawberryWeb.AppChannel do
  use StrawberryWeb, :channel

  alias Strawberry.{Accounts, Apps, Mailbox}
  alias Strawberry.Music.Policy

  @impl true
  def join(topic, _params, socket) do
    if authorized?(socket, topic) do
      schedule_access_check()
      {:ok, socket}
    else
      {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_info(:check_access, socket) do
    if authorized?(socket, socket.topic) do
      schedule_access_check()
      {:noreply, socket}
    else
      {:stop, :normal, socket}
    end
  end

  defp authorized?(socket, topic) do
    with {:ok, actor} <- Accounts.refresh_key(socket.assigns.actor.key_id) do
      allowed_topic?(topic, actor)
    else
      :error -> false
    end
  end

  defp allowed_topic?("app:music", actor), do: Policy.allowed?(:app_channel, actor)

  defp allowed_topic?("app:" <> app_id, actor) do
    case Apps.fetch(app_id) do
      nil -> false
      app -> Apps.readable?(app, actor.scopes)
    end
  end

  defp allowed_topic?("mailbox:" <> user_id, actor) do
    Mailbox.authorize(actor, :read) == {:ok, user_id}
  end

  defp schedule_access_check, do: Process.send_after(self(), :check_access, 30_000)
end
