defmodule StrawberryWeb.MinecraftTest do
  use StrawberryWeb.ConnCase
  import Phoenix.LiveViewTest
  import Phoenix.ChannelTest, only: [subscribe_and_join: 2, assert_push: 2, assert_push: 3]
  alias Strawberry.{Accounts, Minecraft}

  @fixture File.read!("integrations/minecraft/fixtures/snapshot-v1.json") |> Jason.decode!()

  setup do
    {:ok, user} = Accounts.bootstrap_user(:superuser, "mc-admin", "local-test-password")
    {:ok, {server, writer}} = Minecraft.create(user, "Survival", "90")
    {:ok, {key, reader}} = Minecraft.issue_reader(user, server, "Dashboard", "30")
    %{user: user, server: server, writer: writer, reader: reader, key: key}
  end

  test "REST and Channels share server isolation and freshness", ctx do
    id = ctx.server.id
    path = "/v1/minecraft/servers/#{id}/state"
    {:ok, {other, other_writer}} = Minecraft.create(ctx.user, "Creative", "never")
    other_path = "/v1/minecraft/servers/#{other.id}/state"

    assert response(put(api(ctx.reader), path, @fixture), 403)
    assert response(put(api(other_writer), path, @fixture), 403)
    assert response(get(api(ctx.reader), other_path), 403)
    assert response(get(api(ctx.writer), path), 403)
    assert response(put(api(ctx.writer), path, %{"version" => 2}), 422)
    assert %{"status" => "waiting"} = json_response(get(api(ctx.reader), path), 200)

    info = %{auth_token: ctx.reader, peer_data: %{address: {127, 0, 0, 1}}}

    {:ok, socket} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{}, connect_info: info)

    assert {:error, _} = subscribe_and_join(socket, "minecraft:server:#{other.id}")
    assert {:ok, %{status: "waiting"}, _} = subscribe_and_join(socket, "minecraft:server:#{id}")

    assert response(put(api(ctx.writer), path, @fixture), 204)
    assert_push "snapshot", %{snapshot: @fixture}
    assert %{"snapshot" => @fixture} = json_response(get(api(ctx.reader), path), 200)
    assert_push "stale", %{status: "stale", snapshot: @fixture}, 4_000
    assert response(put(api(ctx.writer), path, @fixture), 204)
    assert_push "snapshot", %{status: "live"}

    assert {:error, _} = Minecraft.rotate(ctx.user, ctx.server, "invalid")
    assert {:ok, _} = Accounts.authenticate_key(ctx.writer)
    assert {:ok, new_key} = Minecraft.rotate(ctx.user, ctx.server, "30")
    assert response(put(api(ctx.writer), path, @fixture), 401)
    assert response(put(api(new_key), path, @fixture), 204)
    assert :ok = Minecraft.revoke_reader(ctx.user, ctx.server, ctx.key.id)
    assert response(get(api(ctx.reader), path), 401)
  end

  test "backoffice provisions servers, rotates writers and issues scoped readers", ctx do
    conn = signed_in(ctx.user)
    {:ok, view, _} = live(conn, "/admin/minecraft")
    view |> form("#create-server", name: "New world", lifetime: "30") |> render_submit()
    assert has_element?(view, "#new-api-key", "writer-key:")
    server = Enum.find(Minecraft.servers(ctx.user), &(&1.name == "New world"))
    {:ok, detail, _} = live(conn, "/admin/minecraft/servers/#{server.id}")
    refute has_element?(detail, "#new-api-key")
    detail |> form("#issue-reader", label: "Desk", lifetime: "90") |> render_submit()
    assert has_element?(detail, "#new-api-key", "stb_")
    detail |> form("#rotate-writer", lifetime: "90") |> render_submit()
    assert has_element?(detail, "#new-api-key", server.id)
    assert has_element?(detail, "#server-keys", "Revoked")
    assert :ok = Minecraft.publish(server.id, @fixture)
    _ = :sys.get_state(detail.pid)
    assert has_element?(detail, "#server-state", "live")
    assert has_element?(view, "#servers-#{server.id}", "0/20 players")
  end

  test "only owners manage servers and only bound keys can be issued", ctx do
    {:ok, regular} = Accounts.bootstrap_user(:regular, "mc-guest", "local-test-password")
    assert {:error, _} = Minecraft.create(regular, "Guest", "90")
    assert {:error, _} = Minecraft.rotate(regular, ctx.server, "never")
    assert {:error, _} = Accounts.create_key(ctx.user, "minecraft", "writer", "Loose", "30")
    assert {:error, {:redirect, %{to: "/admin"}}} = live(signed_in(regular), "/admin/minecraft")
    {:ok, other} = Accounts.bootstrap_user(:superuser, "mc-other", "local-test-password")
    assert {:error, _} = Minecraft.issue_reader(other, ctx.server, "Desk", "90")
    assert {:error, _} = Minecraft.revoke_reader(other, ctx.server, ctx.key.id)

    assert {:error, {:redirect, %{to: "/admin/minecraft"}}} =
             live(signed_in(other), "/admin/minecraft/servers/#{ctx.server.id}")
  end

  defp signed_in(user),
    do: build_conn() |> init_test_session(%{session_token: Accounts.create_session(user)})

  defp api(token), do: build_conn() |> put_req_header("authorization", "Bearer " <> token)
end
