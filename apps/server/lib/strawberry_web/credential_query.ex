defmodule StrawberryWeb.CredentialQuery do
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, fields) do
    conn = fetch_query_params(conn)

    if Enum.any?(fields, &Map.has_key?(conn.query_params, &1)),
      do: conn |> send_resp(400, "Send credentials in the request body") |> halt(),
      else: conn
  end
end
