defmodule StrawberryWeb.ServiceStatusTest do
  use StrawberryWeb.ConnCase, async: true
  alias Strawberry.{Music, Repo}
  alias Strawberry.Music.{Artwork, CheckMotionArtwork, DecoderCheck}

  test "public status excludes individual owners' connection states", %{conn: conn} do
    {:ok, owner} =
      Strawberry.Accounts.bootstrap_user(:superuser, "status-owner", "local-test-password")

    Music.account(owner.id)
    |> Ecto.Changeset.change(status: :needs_reauthorization)
    |> Repo.update!()

    assert %{"state" => "healthy", "notices" => []} = service(conn)
    assert get_resp_header(get(conn, ~p"/status"), "cache-control") == ["no-store"]
  end

  test "three independent failures open a notice; overlapping issues recover independently", %{
    conn: conn
  } do
    bad = %{track_feed: {:error, "Unexpected data array"}, hq_media: {:error, "Unexpected HLS"}}
    for id <- [10, 10, 11], do: DecoderCheck.record(bad, {:poll, id})
    assert service(conn)["notices"] == []
    DecoderCheck.record(bad, {:poll, 12})
    [first, second] = service(conn)["notices"]
    refute first["id"] == second["id"]
    DecoderCheck.record(%{track_feed: :ok, standard_media: :ok})
    assert service(conn)["notices"] == [first]
    refute Jason.encode!(service(conn)) =~ "HLS"
    DecoderCheck.record(%{hq_media: :ok})
    assert service(conn)["notices"] == []
    assert Repo.get!(DecoderCheck, "hq_media").last_success_at
  end

  test "hourly worker cross-checks two malformed album pages and counts each hour once", %{
    conn: conn
  } do
    Req.Test.stub(Artwork, fn req -> send_resp(req, 200, "<html>Changed markup</html>") end)
    time = DateTime.utc_now()

    for hour <- [0, 0, 1],
        do: CheckMotionArtwork.perform(%{inserted_at: DateTime.add(time, hour, :hour)})

    assert service(conn)["notices"] == []
    CheckMotionArtwork.perform(%{inserted_at: DateTime.add(time, 2, :hour)})
    assert [_] = service(conn)["notices"]
    assert Repo.get!(DecoderCheck, "album_header").failures == 3
    assert Repo.get!(DecoderCheck, "primary_reference").notice_id == nil
  end

  test "a removed reference album and transient backup failure do not page the owner", %{
    conn: conn
  } do
    [primary, _] = Application.fetch_env!(:strawberry, :motion_reference_albums)

    Req.Test.stub(Artwork, fn req ->
      status = if req.request_path == "/us/album/#{primary}", do: 404, else: 429
      send_resp(req, status, "")
    end)

    for hour <- 0..3,
        do:
          CheckMotionArtwork.perform(%{
            inserted_at: DateTime.add(DateTime.utc_now(), hour, :hour)
          })

    assert service(conn)["notices"] == []
  end

  defp service(conn),
    do: conn |> get(~p"/status") |> json_response(200) |> Map.fetch!("services") |> hd()
end
