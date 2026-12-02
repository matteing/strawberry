defmodule StrawberryWeb.AppChannel do
  use StrawberryWeb, :channel

  alias Strawberry.{Access, Accounts}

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

  defp allowed_topic?("app:" <> id, actor),
    do: Access.allowed?(actor, id, :app_channel, :key_binding)

  defp allowed_topic?("mailbox:" <> id, actor),
    do: Access.allowed?(actor, "mailbox", :subscribe, %{user_id: id})

  defp schedule_access_check, do: Process.send_after(self(), :check_access, 30_000)
end
