defmodule StrawberryWeb.MinecraftTest do
  use StrawberryWeb.ConnCase
  import Phoenix.LiveViewTest
  import Phoenix.ChannelTest, only: [subscribe_and_join: 2, assert_push: 2, assert_push: 3]
  alias Strawberry.{Accounts, Minecraft}

  @fixture File.read!("../../integrations/minecraft/fixtures/snapshot-v1.json") |> Jason.decode!()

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

  test "ordered reports tolerate retries, delayed publishers and stale recovery", ctx do
    id = ctx.server.id
    path = "/v1/minecraft/servers/#{id}/reports"
    first = %{"generation" => 120, "sequence" => 8, "snapshot" => @fixture}
    submit = fn report -> post(api(ctx.writer), path, Jason.encode!(report)) end
    assert response(post(api(ctx.reader), path, first), 403)
    assert response(submit.(%{first | "sequence" => 0}), 422)
    StrawberryWeb.Endpoint.subscribe(Minecraft.LiveState.topic(id))
    assert response(submit.(first), 204)
    assert_receive %Phoenix.Socket.Broadcast{event: "snapshot"}
    assert_receive %Phoenix.Socket.Broadcast{event: "stale"}, 4000
    stale = Minecraft.LiveState.read(id)
    assert response(submit.(first), 204)
    assert Minecraft.LiveState.read(id) == stale
    assert response(submit.(%{first | "sequence" => 9}), 204)
    assert %{status: "live"} = Minecraft.LiveState.read(id)
    assert response(submit.(%{first | "generation" => 121, "sequence" => 1}), 204)
    latest = Minecraft.LiveState.read(id)
    assert response(submit.(%{first | "sequence" => 900}), 204)
    assert response(put(api(ctx.writer), "/v1/minecraft/servers/#{id}/state", @fixture), 204)
    assert Minecraft.LiveState.read(id) == latest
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

  test "mixed keys keep state access bound across REST and channels", ctx do
    {:ok, {other, _}} = Minecraft.create(ctx.user, "Other", "30")

    attrs = %{
      scopes: ~w(minecraft:list minecraft:read mailbox:write),
      label: "Console",
      lifetime: "30",
      server_id: ctx.server.id
    }

    assert {:ok, {key, token}} = Accounts.create_key(ctx.user, attrs)
    assert {:error, _} = Accounts.create_key(ctx.user, %{attrs | server_id: nil})
    assert {:error, _} = Accounts.create_key(ctx.user, %{attrs | scopes: ~w(mailbox:write)})
    assert {:error, _} = Accounts.create_key(ctx.user, %{attrs | scopes: ~w(minecraft:write)})

    assert %{"operations" => ["list", "read"], "server_id" => id} =
             json_response(get(api(token), "/v1/apps/minecraft/capabilities"), 200)

    assert id == ctx.server.id
    assert response(get(api(token), "/v1/minecraft/servers/#{id}/state"), 200)
    assert response(get(api(token), "/v1/minecraft/servers/#{other.id}/state"), 403)
    info = %{auth_token: token, peer_data: %{address: {127, 0, 0, 1}}}

    {:ok, socket} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{}, connect_info: info)

    assert {:error, _} = subscribe_and_join(socket, "minecraft:server:#{other.id}")
    assert {:ok, _, _} = subscribe_and_join(socket, "minecraft:server:#{id}")
    assert :ok = Minecraft.revoke_reader(ctx.user, ctx.server, key.id)
    assert response(post(api(token), "/v1/apps/mailbox/access"), 401)
  end

  test "rotation keeps a mixed publisher's scopes and retires its old key", ctx do
    {:ok, old} = Accounts.authenticate_key(ctx.writer)
    :ok = Accounts.revoke_key(ctx.user, old.key_id)
    scopes = ~w(minecraft:write music:public:read)

    {:ok, {_, token}} =
      Accounts.create_key(ctx.user, %{
        scopes: scopes,
        label: "Publisher",
        lifetime: "30",
        server_id: ctx.server.id
      })

    assert {:ok, replacement} = Minecraft.rotate(ctx.user, ctx.server, "90")
    assert :error = Accounts.authenticate_key(token)

    assert {:ok, %{scopes: ^scopes, minecraft_server_id: id}} =
             Accounts.authenticate_key(replacement)

    assert id == ctx.server.id
  end

  test "directory keys list only owned servers and never grant state access", ctx do
    path = "/v1/minecraft/servers"
    {:ok, other} = Accounts.bootstrap_user(:superuser, "other-directory", "local-test-password")
    {:ok, {_, token}} = Accounts.create_key(ctx.user, "minecraft", "directory", "Picker", "30")
    {:ok, {_, other_token}} = Accounts.create_key(other, "minecraft", "directory", "Picker", "30")

    assert %{"operations" => ["list"], "server_id" => nil} =
             json_response(get(api(token), "/v1/apps/minecraft/capabilities"), 200)

    assert %{"operations" => ["write"], "server_id" => bound} =
             json_response(get(api(ctx.writer), "/v1/apps/minecraft/capabilities"), 200)

    assert response(get(api(token), "/v1/apps/minecraft/access"), 200)
    assert bound == ctx.server.id
    assert %{"servers" => []} = json_response(get(api(other_token), path), 200)
    assert response(get(build_conn(), path), 401)
    for bound <- [ctx.writer, ctx.reader], do: assert(response(get(api(bound), path), 403))
    assert response(get(api(token), path <> "/#{ctx.server.id}/state"), 403)
    assert response(put(api(token), path <> "/#{ctx.server.id}/state", @fixture), 403)

    assert %{
             "servers" => [
               %{"status" => "waiting", "online" => nil, "motd" => nil, "join_address" => nil}
             ]
           } =
             json_response(get(api(token), path), 200)

    assert {:error, _} = Minecraft.update_address(other, ctx.server.id, "other.example")

    for invalid <- ["https://play.example", "foo:65536", "foo:abc", "user@foo", "foo/bar"] do
      assert {:error, _} = Minecraft.update_address(ctx.user, ctx.server.id, invalid)
    end

    {:ok, detail, _} = live(signed_in(ctx.user), "/admin/minecraft/servers/#{ctx.server.id}")
    detail |> form("#join-address", join_address: "play.example.com:25566") |> render_submit()
    assert :ok = Minecraft.publish(ctx.server.id, @fixture)

    assert %{
             "servers" => [
               %{
                 "status" => "live",
                 "online" => 0,
                 "capacity" => 20,
                 "name" => "Survival",
                 "motd" => "Bring a bed.",
                 "join_address" => "play.example.com:25566"
               }
             ]
           } = json_response(get(api(token), path), 200)

    assert :ok = Minecraft.publish(ctx.server.id, Map.delete(@fixture, "motd"))
    assert %{"servers" => [%{"motd" => nil}]} = json_response(get(api(token), path), 200)

    assert {:error, :invalid_input} =
             Minecraft.publish(ctx.server.id, Map.put(@fixture, "motd", %{}))
  end

  defp signed_in(user),
    do: build_conn() |> init_test_session(%{session_token: Accounts.create_session(user)})

  defp api(token),
    do:
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer " <> token)
end
