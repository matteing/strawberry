defmodule StrawberryWeb.MuniTest do
  use StrawberryWeb.ConnCase
  require Phoenix.LiveViewTest
  import Phoenix.ChannelTest, only: [subscribe_and_join: 2, assert_push: 2]
  alias Strawberry.{Accounts, Muni}
  alias Strawberry.Muni.{Commute, Feed, Provider}
  @leg %{"route" => "N", "direction" => "Ocean Beach", "code" => "14510"}
  @private %{
    "label" => "Private fixture",
    "street_address" => "123 Fictional Lane",
    "latitude" => 37.7604,
    "longitude" => -122.505
  }

  defp owner(name), do: elem(Accounts.bootstrap_user(:superuser, name, "local-test-password"), 1)
  defp api(key), do: put_req_header(build_conn(), "authorization", "Bearer " <> key)

  defp issue(user, ids),
    do:
      Accounts.create_key(user, %{
        scopes: ~w(mailbox:read muni:read),
        label: "Display",
        lifetime: "30",
        commute_ids: ids
      })

  defp socket(token) do
    {:ok, s} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{},
        connect_info: %{auth_token: token, peer_data: %{address: {127, 0, 0, 1}}}
      )

    s
  end

  test "Home and Work accept an address independently and automatically plan both directions" do
    user = owner("route-review")
    assert redirected_to(get(build_conn(), "/admin/muni")) == "/admin/login"
    session = init_test_session(build_conn(), %{session_token: Accounts.create_session(user)})
    {:ok, regular} = Accounts.bootstrap_user(:regular, "visitor", "local-test-password")

    assert response(
             get(
               init_test_session(build_conn(), %{session_token: Accounts.create_session(regular)}),
               "/admin/muni"
             ),
             403
           )

    {:ok, view, html} = Phoenix.LiveViewTest.live(session, "/admin/muni")
    assert html =~ "Home address"
    assert html =~ "Work address"
    refute html =~ "Private places"

    Req.Test.stub(Strawberry.Muni.Geocoder, fn conn ->
      dest = Plug.Conn.fetch_query_params(conn).query_params["address"]

      matches =
        case dest do
          "1 Test Street, San Francisco, CA" ->
            [%{matchedAddress: "fixture", coordinates: %{x: -122.505, y: 37.7604}}]

          _ ->
            []
        end

      Req.Test.json(conn, %{result: %{addressMatches: matches}})
    end)

    submit = fn role, attrs ->
      Phoenix.LiveViewTest.render_submit(view, "save-location", %{
        "role" => role,
        "place" => attrs
      })
    end

    submit.("work", %{"mode" => "pin", "latitude" => 37.737, "longitude" => -122.389})
    assert Muni.commutes(user) == []
    assert submit.("home", %{"street_address" => "unknown"}) =~ "more specific"
    assert submit.("home", %{"street_address" => "1 Test Street"}) =~ "One transfer"
    [back, out] = Muni.commutes(user)
    assert Enum.map(out.legs, & &1["route"]) == ~w(N T)
    assert Enum.map(back.legs, & &1["route"]) == ~w(T N)

    assert submit.("home", %{"mode" => "pin", "latitude" => 36.0, "longitude" => -120.0}) =~
             "No Metro route"

    assert Enum.all?(Muni.commutes(user), &(&1.legs == []))
    assert length(Muni.places(user)) == 2
    Phoenix.LiveViewTest.render_click(view, "remove-location", %{"role" => "work"})
    assert Muni.commutes(user) == []
    assert [%{role: "home"}] = Muni.places(user)
  end

  test "the open backoffice receives live arrivals and marks old or empty predictions" do
    user = owner("live-commuter")
    {:ok, []} = Muni.set_location(user, "home", Map.put(@private, "mode", "pin"))

    {:ok, [outbound, _]} =
      Muni.set_location(user, "work", %{
        "mode" => "pin",
        "latitude" => 37.7763,
        "longitude" => -122.3941
      })

    session = init_test_session(build_conn(), %{session_token: Accounts.create_session(user)})
    {:ok, view, html} = Phoenix.LiveViewTest.live(session, "/admin/muni")
    assert html =~ "Waiting for the first update"
    [leg] = outbound.legs
    code = leg["code"]
    now = DateTime.utc_now(:second)

    values =
      for minutes <- [3, 6, 12],
          do:
            {leg["route"], String.downcase(leg["direction"]), DateTime.add(now, minutes, :minute),
             nil, false}

    original = :sys.get_state(Feed).stops
    on_exit(fn -> :sys.replace_state(Feed, &%{&1 | stops: original}) end)

    sample = fn timestamp, rows ->
      :sys.replace_state(Feed, fn state -> put_in(state.stops[code], {timestamp, rows}) end)
      Phoenix.PubSub.broadcast(Strawberry.PubSub, Muni.topic(outbound.id), :refresh)
      Phoenix.LiveViewTest.render(view)
    end

    assert sample.(now, values) =~ "Live · 3 min and 6 min"
    assert sample.(DateTime.add(now, -65), values) =~ "Feed delayed · last updated 1 min ago"
    assert sample.(now, []) =~ "Live · no upcoming arrivals"
  end

  test "owner locations, atomic grants and private device payloads" do
    a = owner("operator")
    b = owner("another")
    home = Map.put(@private, "mode", "pin")
    work = Map.merge(home, %{"latitude" => 37.7763, "longitude" => -122.3941})

    for user <- [a, b] do
      assert {:ok, []} = Muni.set_location(user, "home", home)
      assert {:ok, [_, _]} = Muni.set_location(user, "work", work)
    end

    [back, c] = Muni.commutes(a)
    [_, foreign] = Muni.commutes(b)
    assert {back.label, c.label} == {"To home", "To work"}
    assert {:error, _} = issue(a, [c.id, foreign.id])
    assert Accounts.list_keys(a) == []
    assert {:error, _} = issue(a, [])
    {:ok, {key, token}} = issue(a, [c.id])

    assert %{"commutes" => [%{"id" => id, "label" => "To work"}]} =
             json_response(get(api(token), "/v1/muni/commutes"), 200)

    assert id == c.id
    assert response(get(api(token), "/v1/muni/commutes/#{foreign.id}/arrivals"), 403)
    assert {:error, _} = subscribe_and_join(socket(token), "muni:commute:#{foreign.id}")
    path = "/v1/muni/commutes/#{id}/arrivals"
    board = json_response(get(api(token), path), 200)
    assert Map.keys(board) |> Enum.sort() == ~w(id label legs revision)
    assert [leg] = board["legs"]

    assert Map.keys(leg) |> Enum.sort() ==
             ~w(arrivals direction last_success_at position route status stop)

    for value <- Map.values(@private), do: refute(Jason.encode!(board) =~ to_string(value))
    {:ok, baseline, channel} = subscribe_and_join(socket(token), "muni:commute:#{id}")
    assert Jason.decode!(Jason.encode!(baseline)) == board

    {:ok, [updated, _]} =
      Muni.set_location(
        a,
        "work",
        Map.merge(work, %{"latitude" => 37.737, "longitude" => -122.389})
      )

    assert updated.id == id
    assert_push "arrivals", %{label: "To work"}
    {:ok, new_baseline, _} = subscribe_and_join(socket(token), "muni:commute:#{id}")
    assert new_baseline.revision > baseline.revision
    ref = Process.monitor(channel.channel_pid)
    assert :ok = Muni.revoke_grant(a, key.id, id)
    assert_receive {:DOWN, ^ref, :process, _, _}
    assert response(get(api(token), path), 403)

    assert json_response(get(api(token), "/v1/apps/muni/capabilities"), 200)["operations"] == [
             "list"
           ]

    assert json_response(get(api(token), "/v1/muni/commutes"), 200) == %{"commutes" => []}
    assert response(get(api(token), "/v1/apps/mailbox/access"), 200)
    Accounts.revoke_key(a, key.id)
    assert response(get(api(token), path), 401)
  end

  test "shared public stops, elapsed predictions, independent freshness and same-trip transfers" do
    now = ~U[2026-12-01 19:00:00Z]
    leg = Map.put(@leg, "alight", "14509")

    c = %Commute{
      id: Ecto.UUID.generate(),
      label: "Test",
      legs: [leg, %{"route" => "T", "code" => "17397", "direction" => "Sunnydale"}],
      buffer_minutes: 2
    }

    assert Enum.sort(Feed.stop_codes([{1, c.legs}, {2, c.legs}])) == ~w(14509 14510 17397)
    assert [%{status: "waiting"}, %{status: "waiting"}] = Feed.board(c, %{}, now).legs

    row = fn route, dir, minutes, trip, departure ->
      {route, dir, DateTime.add(now, minutes, :minute), trip, departure}
    end

    first = row.("N", "ocean beach", 2, "first", false)

    cache =
      Feed.merge(
        %{},
        [
          {"14510", {:ok, [first, first, row.("N", "ocean beach", -1, "old", false)]}},
          {"14509", {:ok, [row.("N", "ocean beach", 4, "other", false)]}},
          {"17397", {:ok, [row.("T", "sunnydale", 8, "second", true)]}}
        ],
        now
      )

    assert [%{transfer: %{status: "unknown"}, arrivals: [_]}, _] = Feed.board(c, cache, now).legs

    cache =
      Feed.merge(cache, [{"14509", {:ok, [row.("N", "ocean beach", 4, "first", false)]}}], now)

    assert [%{transfer: %{status: "feasible"}}, _] = Feed.board(c, cache, now).legs
    later = DateTime.add(now, 46)
    partial = Feed.merge(cache, [{"14510", {:error, :unavailable}}, {"17397", {:ok, []}}], later)

    assert [%{status: "stale", last_success_at: ^now}, %{status: "live", arrivals: []}] =
             Feed.board(c, partial, later).legs

    assert [%{status: "stale", arrivals: []}, %{status: "stale"}] =
             Feed.board(c, partial, DateTime.add(now, 130)).legs

    recovered = Feed.merge(partial, [{"14510", {:ok, []}}], later)
    assert [%{status: "live", arrivals: []}, _] = Feed.board(c, recovered, later).legs

    assert {:ok, [{"N", "ocean beach", _, nil, nil}]} =
             Provider.normalize([
               %{
                 "route" => %{"id" => "N"},
                 "values" => [
                   %{
                     "direction" => %{"destinationName" => "Ocean Beach"},
                     "timestamp" => DateTime.to_unix(now, :millisecond)
                   }
                 ]
               }
             ])
  end
end
