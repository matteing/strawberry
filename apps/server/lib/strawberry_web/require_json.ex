defmodule StrawberryWeb.RequireJSON do
  import Plug.Conn
  alias StrawberryWeb.ErrorJSON

  def init(options), do: options

  def call(%{assigns: %{actor: _}, method: method} = conn, _)
      when method in ["PUT", "POST", "PATCH"] do
    segments = Enum.map(conn.path_info, &URI.decode/1)

    case Phoenix.Router.route_info(StrawberryWeb.Router, method, segments, conn.host) do
      %{json_body: true} -> require_json(conn)
      _ -> conn
    end
  end

  def call(conn, _), do: conn

  defp require_json(conn) do
    with [header] <- get_req_header(conn, "content-type"),
         {:ok, "application", "json", _params} <- Plug.Conn.Utils.content_type(header) do
      conn
    else
      _ -> ErrorJSON.send(conn, 415)
    end
  end
end
