defmodule StrawberryWeb.BrowserOrigin do
  import Plug.Conn

  def init(opts), do: opts

  def call(%{path_info: ["admin", "api" | _]} = conn, _opts) do
    conn =
      conn
      |> put_resp_header("cache-control", "no-store")
      |> prepend_resp_headers([{"vary", "Origin"}])

    origin = Application.get_env(:strawberry, :jamos_origin, "https://my.matteing.com")

    case get_req_header(conn, "origin") do
      [] ->
        conn

      [^origin] ->
        conn =
          conn
          |> put_resp_header("access-control-allow-origin", origin)
          |> put_resp_header("access-control-allow-credentials", "true")

        if conn.method == "OPTIONS" do
          conn
          |> put_resp_header("access-control-allow-methods", "GET, POST, PUT, DELETE")
          |> put_resp_header("access-control-allow-headers", "content-type, x-csrf-token")
          |> send_resp(204, "")
          |> halt()
        else
          conn
        end

      _ ->
        conn |> send_resp(403, "") |> halt()
    end
  end

  def call(conn, _opts), do: conn
end
