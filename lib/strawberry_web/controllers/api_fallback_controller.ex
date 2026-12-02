defmodule StrawberryWeb.ApiFallbackController do
  alias StrawberryWeb.ErrorJSON

  def init(options), do: options

  def call(conn, {:error, :forbidden}), do: ErrorJSON.send(conn, 403)
  def call(conn, {:error, :not_found}), do: ErrorJSON.send(conn, 404)
  def call(conn, {:error, :idempotency_conflict}), do: ErrorJSON.send(conn, 409)
  def call(conn, {:error, :invalid_input}), do: ErrorJSON.send(conn, 422)
  def call(conn, {:error, :unavailable}), do: ErrorJSON.send(conn, 503)
  def call(conn, {:error, _reason}), do: ErrorJSON.send(conn, 500)
end
