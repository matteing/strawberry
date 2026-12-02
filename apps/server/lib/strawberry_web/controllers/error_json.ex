defmodule StrawberryWeb.ErrorJSON do
  import Plug.Conn

  def render(template, assigns) do
    {status, _} = Integer.parse(template)
    payload(status, assigns[:conn])
  end

  def send(conn, status) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(payload(status, conn)))
    |> halt()
  end

  defp payload(status, conn) do
    request_id = conn && List.first(get_resp_header(conn, "x-request-id"))

    %{
      code: code(status),
      message: Plug.Conn.Status.reason_phrase(status),
      request_id: request_id || Logger.metadata()[:request_id]
    }
  end

  defp code(400), do: "bad_request"
  defp code(401), do: "invalid_token"
  defp code(403), do: "forbidden"
  defp code(404), do: "not_found"
  defp code(405), do: "method_not_allowed"
  defp code(409), do: "idempotency_conflict"
  defp code(415), do: "unsupported_media_type"
  defp code(422), do: "invalid_input"
  defp code(429), do: "rate_limited"
  defp code(503), do: "service_unavailable"
  defp code(500), do: "internal_error"
  defp code(_), do: "http_error"
end
