defmodule StrawberryWeb.ApiRouteController do
  use StrawberryWeb, :controller
  alias StrawberryWeb.{ErrorJSON, Router}

  def missing(conn, _) do
    methods =
      for method <- ~w(GET POST PUT PATCH DELETE OPTIONS), routed?(method, conn), do: method

    allowed = if "GET" in methods, do: ["HEAD" | methods], else: methods

    case allowed do
      [] -> ErrorJSON.send(conn, 404)
      methods -> conn |> put_resp_header("allow", Enum.join(methods, ", ")) |> ErrorJSON.send(405)
    end
  end

  defp routed?(method, conn) do
    case Phoenix.Router.route_info(
           Router,
           method,
           Enum.map(conn.path_info, &URI.decode/1),
           conn.host
         ) do
      %{plug: __MODULE__} -> false
      %{plug: _} -> true
      _ -> false
    end
  end
end
