defmodule StrawberryWeb.DeviceSocketTest do
  use StrawberryWeb.ConnCase
  import Phoenix.ChannelTest

  alias Strawberry.Accounts
  alias StrawberryWeb.DeviceSocket

  test "a socket requires a valid bearer token and a topic requires read access" do
    {:ok, user} = Accounts.bootstrap_user(:regular, "socket-user", "local-test-password")
    {:ok, {_, write_only}} = Accounts.create_key(user, "mailbox", "write_only", "Button", "never")
    {:ok, {key, token}} = Accounts.create_key(user, "mailbox", "read_write", "Bar", "never")

    assert :error =
             Phoenix.ChannelTest.connect(DeviceSocket, %{}, connect_info: connect_info("invalid"))

    assert {:ok, writer} =
             Phoenix.ChannelTest.connect(DeviceSocket, %{},
               connect_info: connect_info(write_only)
             )

    assert {:error, %{reason: "forbidden"}} = subscribe_and_join(writer, "app:mailbox")

    assert {:ok, reader} =
             Phoenix.ChannelTest.connect(DeviceSocket, %{}, connect_info: connect_info(token))

    assert {:error, %{reason: "forbidden"}} = subscribe_and_join(reader, "app:music")
    assert {:ok, _, _} = subscribe_and_join(reader, "app:mailbox")

    @endpoint.subscribe(Accounts.socket_id(key.id))
    assert :ok = Accounts.revoke_key(user, key.id)
    assert_broadcast "disconnect", %{}

    assert :error =
             Phoenix.ChannelTest.connect(DeviceSocket, %{}, connect_info: connect_info(token))

    assert {:error, %{reason: "forbidden"}} = subscribe_and_join(reader, "app:mailbox")
  end

  defp connect_info(token), do: %{auth_token: token, peer_data: %{address: {10, 0, 0, 78}}}
end
