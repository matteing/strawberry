defmodule StrawberryWeb.ClientIP do
  import Plug.Conn
  alias Strawberry.RateLimit

  def prepare(conn) do
    conn =
      if Application.get_env(:strawberry, :fly_proxy, false) do
        case get_req_header(conn, "fly-client-ip") do
          [value] -> %{conn | remote_ip: parse(value, conn.remote_ip)}
          _ -> conn
        end
      else
        conn
      end

    case conn.path_info do
      [socket, "websocket"] when socket in ["socket", "music-socket", "metrics-socket"] ->
        case RateLimit.check(:api_ip, conn.remote_ip) do
          :ok ->
            conn

          {:limited, seconds} ->
            conn
            |> put_resp_header("retry-after", Integer.to_string(seconds))
            |> StrawberryWeb.ErrorJSON.send(429)
        end

      _ ->
        conn
    end
  end

  defp parse(value, fallback) do
    case :inet.parse_strict_address(:binary.bin_to_list(value)) do
      {:ok, ip} -> ip
      _ -> fallback
    end
  end
end
