defmodule StrawberryWeb.MuniTest do
  use StrawberryWeb.ConnCase
  import Phoenix.ChannelTest, only: [subscribe_and_join: 2, assert_push: 2]
  alias Strawberry.{Accounts, Muni}
  alias Strawberry.Muni.{Commute, Place, Feed, Provider}
  @leg %{"route" => "N", "direction" => "Ocean Beach", "code" => "14510"}
  @private %{
    "label" => "Private fixture",
    "street_address" => "123 Fictional Lane",
    "latitude" => 37.711234,
    "longitude" => -122.411234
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

  defp attrs(p),
    do: %{"label" => "Morning", "origin_id" => p.id, "destination_id" => p.id, "legs" => [@leg]}

  defp socket(token) do
    {:ok, s} =
      Phoenix.ChannelTest.connect(StrawberryWeb.DeviceSocket, %{},
        connect_info: %{auth_token: token, peer_data: %{address: {127, 0, 0, 1}}}
      )

    s
  end

  test "only the signed-in operator can submit an address lookup" do
    path = "/admin/muni/address-search"
    params = %{"street_address" => "1 Test St, San Francisco, CA"}
    assert redirected_to(post(build_conn(), path, params)) == "/admin/login"
    {:ok, regular} = Accounts.bootstrap_user(:regular, "visitor", "local-test-password")

    session = fn user ->
      init_test_session(build_conn(), %{session_token: Accounts.create_session(user)})
    end

    assert response(post(session.(regular), path, params), 403)
    operator = session.(owner("map-editor"))
    assert json_response(post(operator, path, %{"street_address" => " "}), 422)

    Req.Test.stub(Strawberry.Muni.Geocoder, fn conn ->
      assert Plug.Conn.fetch_query_params(conn).query_params["address"] ==
               params["street_address"]

      Req.Test.json(conn, %{
        result: %{
          addressMatches: [%{matchedAddress: "Test match", coordinates: %{x: -122.4, y: 37.7}}]
        }
      })
    end)

    assert %{"matches" => [%{"label" => "Test match", "latitude" => 37.7, "longitude" => -122.4}]} =
             json_response(post(operator, path, params), 200)
  end

  test "owner forms, same-owner references, atomic grants and private device payloads" do
    a = owner("operator")
    b = owner("another")
    session = init_test_session(build_conn(), %{session_token: Accounts.create_session(a)})
    assert redirected_to(get(build_conn(), "/admin/muni")) == "/admin/login"

    assert redirected_to(post(session, "/admin/muni/places", %{"place" => @private})) ==
             "/admin/muni"

    [place] = Muni.places(a)

    assert html_response(get(session, "/admin/muni?place=#{place.id}"), 200) =~
             @private["street_address"]

    {:ok, other} = Muni.save(Place, b, nil, @private)
    assert {:error, _} = Muni.save(Commute, a, nil, Map.put(attrs(place), "origin_id", other.id))

    form = %{
      "commute" => Map.delete(attrs(place), "legs"),
      "platform" => ["N/14510"],
      "direction" => ["Ocean Beach"]
    }

    assert redirected_to(post(session, "/admin/muni/commutes", form)) == "/admin/muni"
    [c] = Muni.commutes(a)
    assert {:error, _} = Muni.delete(Place, a, place.id)
    {:ok, foreign} = Muni.save(Commute, b, nil, attrs(other))
    assert {:error, _} = issue(a, [c.id, foreign.id])
    assert Accounts.list_keys(a) == []
    assert {:error, _} = issue(a, [])
    {:ok, {key, token}} = issue(a, [c.id])

    assert %{"commutes" => [%{"id" => id, "label" => "Morning"}]} =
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
    {:ok, _} = Muni.save(Commute, a, id, %{"label" => "Evening"})
    assert_push "arrivals", %{label: "Evening"}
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
