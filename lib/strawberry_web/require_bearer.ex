defmodule StrawberryWeb.RequireBearer do
  import Plug.Conn

  alias Strawberry.{Accounts, RateLimit}
  alias StrawberryWeb.ErrorJSON

  def init(options), do: options

  def call(%{path_info: [segment | _]} = conn, _options) do
    # Phoenix decodes each path segment once when matching routes.
    if URI.decode(segment) == "v1", do: require_bearer(conn), else: conn
  end

  def call(conn, _options), do: conn

  def require_actor(%{assigns: %{actor: %{key_id: _, user_id: _, scopes: _}}} = conn, _opts),
    do: conn

  def require_actor(conn, _opts), do: conn |> api_response() |> unauthorized()

  defp require_bearer(conn) do
    conn = api_response(conn)

    with :ok <- RateLimit.check(:api_ip, conn.remote_ip),
         {:ok, actor} <- authenticate(conn),
         :ok <- RateLimit.check(:api_key, actor.key_id) do
      assign(conn, :actor, actor)
    else
      {:limited, seconds} ->
        conn |> put_resp_header("retry-after", Integer.to_string(seconds)) |> ErrorJSON.send(429)

      {:error, :unavailable} ->
        ErrorJSON.send(conn, 503)

      :error ->
        unauthorized(conn)
    end
  end

  defp api_response(conn),
    do:
      conn |> put_private(:phoenix_format, "json") |> put_resp_header("cache-control", "no-store")

  defp unauthorized(conn),
    do: conn |> put_resp_header("www-authenticate", "Bearer") |> ErrorJSON.send(401)

  defp authenticate(conn) do
    case get_req_header(conn, "authorization") do
      [<<scheme::binary-size(6), " ", token::binary>>] ->
        if String.downcase(scheme) == "bearer", do: Accounts.authenticate_key(token), else: :error

      _ ->
        :error
    end
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
  end
end
