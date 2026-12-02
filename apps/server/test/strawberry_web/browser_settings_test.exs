defmodule StrawberryWeb.BrowserSettingsTest do
  use StrawberryWeb.ConnCase
  alias Strawberry.Accounts

  test "locations, reader grants, rotation and phrases are scoped to a browser operator", %{
    conn: conn
  } do
    session = fn role, name ->
      {:ok, user} = Accounts.bootstrap_user(role, name, "local-settings-test-password")
      init_test_session(conn, %{session_token: Accounts.create_session(user)})
    end

    admin = session.(:superuser, "settings-owner")
    other = session.(:superuser, "settings-other")
    regular = session.(:regular, "settings-reader")

    for path <-
          ~w(/admin/api/muni/settings /admin/api/minecraft/settings /admin/api/mailbox/phrases) do
      assert response(get(conn, path), 401) == ""
      assert response(get(regular, path), 403) == ""
    end

    home = %{"mode" => "pin", "latitude" => 37.77, "longitude" => -122.42}
    assert response(put(admin, "/admin/api/muni/locations/home", home), 204) == ""

    assert response(
             put(admin, "/admin/api/muni/locations/work", %{home | "longitude" => -122.40}),
             204
           ) == ""

    assert length(json_response(get(admin, "/admin/api/monitor/muni"), 200)["boards"]) == 2
    assert json_response(get(other, "/admin/api/muni/settings"), 200)["places"] == []
    assert response(delete(admin, "/admin/api/muni/locations/home"), 204) == ""
    mine = "/admin/api/minecraft/servers"

    assert %{"secret" => config} =
             json_response(post(admin, mine, %{name: "Orchard", lifetime: "90"}), 200)

    assert config =~ "writer-key:"

    assert %{"servers" => [%{"id" => id}]} =
             json_response(get(admin, "/admin/api/minecraft/settings"), 200)

    path = mine <> "/" <> id
    assert response(post(other, path, %{action: "rotate", lifetime: "90"}), 404) == ""

    assert response(
             post(admin, path, %{action: "address", join_address: "play.example.test"}),
             204
           ) == ""

    assert %{"secret" => _} =
             json_response(
               post(admin, path, %{action: "reader", label: "Desk", lifetime: "90"}),
               200
             )

    assert %{"servers" => [%{"readers" => [%{"id" => key}]}]} =
             json_response(get(admin, "/admin/api/minecraft/settings"), 200)

    assert response(post(admin, path, %{action: "revoke", key: key}), 204) == ""

    assert %{"secret" => rotated} =
             json_response(post(admin, path, %{action: "rotate", lifetime: "90"}), 200)

    refute rotated == config
    phrases = "/admin/api/mailbox/phrases"
    assert response(post(admin, phrases, %{text: "From JamOS"}), 204) == ""
    rows = json_response(get(admin, phrases), 200)["phrases"]
    phrase = Enum.find(rows, &(&1["text"] == "From JamOS"))
    assert response(put(admin, phrases <> "/" <> phrase["id"], %{text: "Revised"}), 204) == ""
    assert response(delete(admin, phrases <> "/" <> phrase["id"]), 204) == ""
  end
end
