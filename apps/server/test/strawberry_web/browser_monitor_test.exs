defmodule StrawberryWeb.BrowserMonitorTest do
  use StrawberryWeb.ConnCase
  alias Strawberry.Accounts

  test "only operators can read monitor snapshots", %{conn: conn} do
    {:ok, user} = Accounts.bootstrap_user(:regular, "monitor-reader", "local-monitor-password")
    regular = init_test_session(conn, %{session_token: Accounts.create_session(user)})

    for app <- ~w(music muni minecraft tasks) do
      path = "/admin/api/monitor/" <> app
      assert response(get(conn, path), 401) == ""
      assert response(get(regular, path), 403) == ""
    end
  end

  test "operator receives bounded task metadata and scoped app snapshots", %{conn: conn} do
    {:ok, admin} = Accounts.bootstrap_user(:superuser, "monitor-admin", "local-monitor-password")
    authed = init_test_session(conn, %{session_token: Accounts.create_session(admin)})

    job =
      %{"private" => "private-job-payload"}
      |> Strawberry.Music.PollAccount.new()
      |> Oban.insert!()

    result = get(authed, "/admin/api/monitor/tasks")
    assert get_resp_header(result, "cache-control") == ["no-store"]
    data = json_response(result, 200)
    assert length(data["minutes"]) == 12
    assert Enum.any?(data["jobs"], &(&1["id"] == to_string(job.id)))
    assert Enum.any?(data["queues"], &(&1["queue"] == "music_poll"))
    refute String.contains?(result.resp_body, "private-job-payload")
    assert %{"recent" => _} = json_response(get(authed, "/admin/api/monitor/music"), 200)
    assert %{"boards" => []} = json_response(get(authed, "/admin/api/monitor/muni"), 200)
    assert %{"servers" => []} = json_response(get(authed, "/admin/api/monitor/minecraft"), 200)
  end
end
