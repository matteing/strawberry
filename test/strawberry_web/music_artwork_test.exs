defmodule StrawberryWeb.MusicArtworkTest do
  use StrawberryWeb.ConnCase, async: true

  alias Strawberry.Accounts
  alias Strawberry.Music.Artwork

  @cdn "https://mvod.itunes.apple.com/music/"
  @path "/v1/music/artwork"

  setup do
    {:ok, user} = Accounts.bootstrap_user(:superuser, "owner", "local-test-password")
    {:ok, {_, key}} = Accounts.create_key(user, "music", "website", "Site", "90")
    %{conn: put_req_header(build_conn(), "authorization", "Bearer " <> key), user: user}
  end

  test "reads only the matching album's square cover and resolves both qualities", %{conn: conn} do
    Req.Test.stub(Artwork, fn conn ->
      case conn.request_path do
        "/lookup" ->
          Req.Test.json(conn, %{results: [%{trackId: 2, collectionId: 1}]})

        "/us/album/1" ->
          conn |> put_resp_header("location", "/us/album/name/1") |> send_resp(301, "")

        "/us/album/name/1" ->
          send_resp(conn, 200, page(%{"motionDetailSquare" => %{video: @cdn <> "master.m3u8"}}))

        "/music/master.m3u8" ->
          send_resp(
            conn,
            200,
            "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=500,CODECS=\"avc1\",RESOLUTION=1080x1080\nhigh.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS=\"avc1\",RESOLUTION=512x512\nlow.m3u8"
          )

        "/music/" <> level ->
          send_resp(conn, 200, playlist(String.replace_suffix(level, ".m3u8", ".mp4")))
      end
    end)

    assert json_response(get(conn, @path, %{songId: "2"}), 200) == %{
             "standard" => @cdn <> "low.mp4",
             "dominantColor" => nil,
             "hq" => @cdn <> "high.mp4"
           }
  end

  test "static cover, broken page, and unavailable album are distinct", %{conn: conn} do
    Req.Test.stub(Artwork, fn req -> send_resp(req, 200, page(nil)) end)

    assert json_response(get(conn, @path, %{albumId: "1"}), 200) == %{
             "standard" => nil,
             "hq" => nil,
             "dominantColor" => nil
           }

    for {status, body, expected} <- [
          {200, "invalid", 503},
          {200, page(%{"motionDetailSquare" => %{video: "https://example.org/movie"}}), 503},
          {429, "slow down", 503},
          {404, "missing", 404}
        ] do
      Req.Test.stub(Artwork, fn req -> send_resp(req, status, body) end)
      response = get(conn, @path, %{albumId: "1"})
      assert json_response(response, expected)["code"]
      assert get_resp_header(response, "cache-control") == ["private, no-store"]
    end
  end

  test "a static album carries its color and a video failure preserves it", %{conn: conn} do
    for {videos, retryable} <- [
          {nil, false},
          {%{"motionDetailSquare" => %{"video" => "broken"}}, true}
        ] do
      Req.Test.stub(Artwork, fn req -> send_resp(req, 200, page(videos, "CA003A")) end)
      result = json_response(get(conn, @path, %{albumId: "1"}), 200)
      assert result["dominantColor"] == "#ca003a"
      assert result["standard"] == nil
      assert Map.get(result, "retryable", false) == retryable
    end
  end

  test "keeps the preview if HQ temporarily fails", %{conn: conn} do
    Req.Test.stub(Artwork, fn req ->
      case req.request_path do
        "/us/album/1" ->
          send_resp(req, 200, page(%{"motionDetailSquare" => %{video: @cdn <> "master"}}))

        "/music/master" ->
          send_resp(
            req,
            200,
            "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS=\"avc1\",RESOLUTION=512x512\nlow\n#EXT-X-STREAM-INF:BANDWIDTH=500,CODECS=\"avc1\",RESOLUTION=1080x1080\nhigh"
          )

        "/music/low" ->
          send_resp(req, 200, playlist("clip.mp4"))

        "/music/high" ->
          send_resp(req, 503, "")
      end
    end)

    assert json_response(get(conn, @path, %{albumId: "1"}), 200) ==
             %{
               "dominantColor" => nil,
               "standard" => @cdn <> "clip.mp4",
               "hq" => @cdn <> "clip.mp4",
               "retryable" => true
             }
  end

  test "repeated broken HQ manifests raise a notice even while standard video succeeds", %{
    conn: conn
  } do
    Req.Test.stub(Artwork, fn req ->
      case req.request_path do
        "/us/album/1" ->
          send_resp(req, 200, page(%{"motionDetailSquare" => %{video: @cdn <> "master"}}))

        "/music/master" ->
          send_resp(
            req,
            200,
            "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS=\"avc1\",RESOLUTION=512x512\nlow\n#EXT-X-STREAM-INF:BANDWIDTH=500,CODECS=\"avc1\",RESOLUTION=1080x1080\nhigh"
          )

        "/music/low" ->
          send_resp(req, 200, playlist("clip.mp4"))

        "/music/high" ->
          send_resp(req, 200, "#EXTM3U\nunsupported")
      end
    end)

    for _ <- 1..3 do
      assert %{"retryable" => true, "standard" => @cdn <> "clip.mp4"} =
               json_response(get(conn, @path, %{albumId: "1"}), 200)
    end

    assert [%{name: "hq_media", failures: 3}] =
             Enum.filter(Strawberry.Music.DecoderCheck.all(), & &1.notice_id)
  end

  test "refuses off-site redirects without following them", %{conn: conn} do
    Req.Test.expect(Artwork, fn req ->
      req |> put_resp_header("location", "https://example.com/private") |> send_resp(302, "")
    end)

    assert json_response(get(conn, @path, %{albumId: "1"}), 503)
    Req.Test.verify!(Artwork)
  end

  test "requires scoped authentication and a catalog identifier", %{conn: conn, user: user} do
    assert json_response(get(build_conn(), @path), 401)
    {:ok, {_, key}} = Accounts.create_key(user, "music", "write_only", "Device", "90")

    assert json_response(
             get(put_req_header(build_conn(), "authorization", "Bearer " <> key), @path),
             403
           )

    for params <- [%{}, %{albumId: "1/2"}, %{songId: "i.abc"}] do
      assert json_response(get(conn, @path, params), 400)
    end
  end

  test "rejects separate initialization, segmented and encrypted media" do
    for body <- [
          playlist("one.mp4") |> String.replace("one.mp4\"", "init.mp4\""),
          playlist("one.mp4") <> "\ntwo.mp4",
          playlist("one.mp4") <> "\n#EXT-X-KEY:METHOD=AES-128"
        ] do
      assert :error = Artwork.Playlist.mp4(body, @cdn <> "media.m3u8")
    end
  end

  defp page(videos, color \\ nil) do
    header = %{
      "id" => "album-detail-header - 1",
      "artwork" => %{dictionary: %{bgColor: color}},
      "videoArtwork" => videos && %{dictionary: videos}
    }

    other = %{
      "id" => "album-detail-header - 2",
      "videoArtwork" => %{dictionary: %{motionDetailSquare: %{video: "wrong"}}}
    }

    data = %{data: [%{data: %{sections: [%{items: [other, header]}]}}]}

    ~s(<script type="application/json" id="serialized-server-data">#{Jason.encode!(data)}</script>)
  end

  defp playlist(file),
    do:
      "#EXTM3U\r\n#EXT-X-MAP:URI=\"#{file}\",BYTERANGE=\"100@0\"\r\n#EXTINF:4,\r\n#EXT-X-BYTERANGE:200@100\r\n#{file}\r\n#EXT-X-ENDLIST"
end
