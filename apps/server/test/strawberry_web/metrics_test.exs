defmodule StrawberryWeb.MetricsTest do
  use StrawberryWeb.ConnCase
  import Phoenix.ChannelTest
  alias Strawberry.{Accounts, Metrics, Repo}
  alias StrawberryWeb.MetricsSocket

  defp bearer(token),
    do:
      build_conn()
      |> put_req_header("authorization", "Bearer " <> token)
      |> put_req_header("content-type", "application/json")

  defp issue(user, host, scope),
    do:
      Accounts.create_key(user, %{
        scopes: [scope],
        metric_host_id: host.id,
        label: "Metrics",
        lifetime: "30"
      })

  test "ordinary accounts independently own same-named machines, keys and subscriptions" do
    {:ok, a} = Accounts.bootstrap_user(:regular, "metrics-a", "test-metrics-password")
    {:ok, b} = Accounts.bootstrap_user(:regular, "metrics-b", "test-metrics-password")
    {:ok, ha} = Metrics.register(a, "home", "studio")
    {:ok, hb} = Metrics.register(b, "home", "studio")
    assert ha.id != hb.id
    assert {:error, :forbidden} = issue(a, hb, "metrics:write")
    assert {:error, :forbidden} = issue(b, ha, "metrics:read")
    token = Accounts.create_session(a)
    browser = init_test_session(build_conn(), %{session_token: token})
    assert [%{"id" => id}] = json_response(get(browser, "/admin/api/metrics/hosts"), 200)["hosts"]
    assert id == ha.id
    assert response(get(build_conn(), "/admin/api/metrics/hosts"), 401) == ""
    assert :error = Phoenix.ChannelTest.connect(MetricsSocket, %{}, connect_info: %{session: %{}})

    assert {:ok, socket} =
             Phoenix.ChannelTest.connect(MetricsSocket, %{},
               connect_info: %{session: %{"session_token" => token}}
             )

    assert {:error, _} = subscribe_and_join(socket, "metrics:" <> hb.id)
    assert {:ok, %{readings: []}, _} = subscribe_and_join(socket, "metrics:" <> ha.id)
    {:ok, {writer, w}} = issue(a, ha, "metrics:write")
    {:ok, {_, r}} = issue(a, ha, "metrics:read")
    {:ok, {_, other}} = issue(b, hb, "metrics:write")

    {:ok, device} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{}, connect_info: %{auth_token: r})

    assert {:error, _} = subscribe_and_join(device, "metrics:" <> hb.id)
    assert {:ok, _, _} = subscribe_and_join(device, "metrics:" <> ha.id)

    {:ok, reporter} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{}, connect_info: %{auth_token: w})

    assert {:error, _} = subscribe_and_join(reporter, "metrics:" <> ha.id)
    data = %{"values" => %{"network.receive_bps" => 8000}}
    path = "/v1/metrics/reports"
    assert response(post(bearer(r), path, data), 403)
    assert response(get(bearer(w), "/v1/metrics/latest"), 403)
    assert response(post(bearer(w), path, Map.put(data, "host_id", hb.id)), 422)
    assert response(post(bearer(other), path, data), 204) == ""
    refute_push "readings", _
    assert Metrics.snapshot(ha) == []
    assert response(post(bearer(w), path, data), 204) == ""
    assert_push "readings", %{readings: [%{value: 8000.0, id: reading_id}]}
    assert hd(Metrics.snapshot(ha)).id == reading_id

    assert %{"host" => %{"id" => ^id}, "readings" => [%{"id" => ^reading_id}]} =
             json_response(get(bearer(r), "/v1/metrics/latest"), 200)

    assert [%{"id" => ^reading_id}] =
             json_response(
               get(bearer(r), "/v1/metrics/history?metric=network.receive_bps&seconds=60"),
               200
             )["readings"]

    assert response(get(bearer(w), "/v1/metrics/history?metric=cpu"), 403)
    assert response(get(bearer(r), "/v1/metrics/history?seconds=901&metric=cpu"), 422)
    assert :ok = Accounts.revoke_key(a, writer.id)
    assert response(post(bearer(w), path, data), 401)
    Accounts.delete_session(token)
    assert {:error, _} = subscribe_and_join(socket, "metrics:" <> ha.id)
    assert response(get(browser, "/admin/api/metrics/hosts"), 401) == ""
  end

  test "server timestamps enforce retention on reads and pruning" do
    {:ok, u} = Accounts.bootstrap_user(:regular, "metrics-ttl", "test-metrics-password")
    {:ok, h} = Metrics.register(u, "home", "studio")

    Repo.insert!(%Metrics.Reading{
      host_id: h.id,
      name: "cpu.load",
      value: 0.5,
      at: DateTime.add(DateTime.utc_now(:microsecond), -901)
    })

    assert [] == Metrics.snapshot(h)
    assert {1, _} = Metrics.prune()
  end
end
