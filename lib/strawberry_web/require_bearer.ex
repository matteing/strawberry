defmodule StrawberryWeb.RequireBearer do
  import Plug.Conn

  alias Strawberry.{Accounts, RateLimit}
  alias StrawberryWeb.ErrorJSON

  def init(options), do: options

  def call(%{path_info: ["v1" | _]} = conn, _options) do
    conn =
      conn |> put_private(:phoenix_format, "json") |> put_resp_header("cache-control", "no-store")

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
        conn |> put_resp_header("www-authenticate", "Bearer") |> ErrorJSON.send(401)
    end
  end

  def call(conn, _options), do: conn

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
