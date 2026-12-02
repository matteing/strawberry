defmodule StrawberryWeb.BrowserMusicController do
  use StrawberryWeb, :controller

  alias Strawberry.Music
  alias Strawberry.Music.{Connection, Credentials}

  plug :require_superuser

  plug StrawberryWeb.CredentialQuery,
       ~w(password signing_key nonce music_user_token)
       when action in [:complete_authorization, :save_key]

  def settings(conn, _) do
    account = Music.account(conn.assigns.actor.id)

    json(conn, %{
      status: account.status,
      encryption_ready: Credentials.configured?(),
      has_key: not is_nil(account.signing_key),
      team_id: account.team_id,
      key_id: account.key_id,
      verified_at: account.verified_at,
      last_success_at: account.last_success_at,
      csrf: Plug.CSRFProtection.get_csrf_token()
    })
  end

  def browser_begin(conn, _) do
    origin = Application.get_env(:strawberry, :jamos_origin, "https://my.matteing.com")
    begin_attempt(conn, origin)
  end

  def save_key(conn, _) do
    case Connection.replace_signing_key(conn.assigns.actor, conn.body_params) do
      {:ok, _} -> send_resp(conn, 204, "")
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  defp begin_attempt(conn, origin) do
    case Connection.begin_authorization(conn.assigns.actor, origin) do
      {:ok, attempt} -> json(conn, attempt)
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  def complete_authorization(conn, _) do
    case Connection.complete_authorization(
           conn.assigns.actor,
           conn.body_params["nonce"],
           conn.body_params["music_user_token"]
         ) do
      :ok -> json(conn, %{status: "scheduled"})
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  defp require_superuser(%{assigns: %{actor: %{role: :superuser}}} = conn, _opts), do: conn

  defp require_superuser(conn, _opts) do
    conn |> send_resp(403, "Forbidden") |> halt()
  end

  defp auth_error(conn, {:rate_limited, seconds} = reason) do
    conn
    |> put_resp_header("retry-after", Integer.to_string(seconds))
    |> put_status(429)
    |> json(%{error: message(reason)})
  end

  defp auth_error(conn, reason) do
    conn |> put_status(error_status(reason)) |> json(%{error: message(reason)})
  end

  defp error_status({:rate_limited, _seconds}), do: 429
  defp error_status(:stale_attempt), do: 409
  defp error_status(:incorrect_password), do: 403

  defp error_status(reason)
       when reason in [
              :developer_token_rejected,
              :upstream_timeout,
              :upstream_unavailable,
              :invalid_response
            ],
       do: 503

  defp error_status(_reason), do: 422

  defp message(:stale_attempt),
    do:
      "This attempt expired or was replaced. Select Retry verification to start a fresh attempt."

  defp message(:incorrect_password), do: "The Strawberry password is incorrect."

  defp message(:invalid_signing_key),
    do: "Enter the Team ID and Key ID and choose a valid .p8 file."

  defp message(:signing_key),
    do: "Apple rejected the signing key. Verify the Team ID, Key ID, and .p8 file."

  defp message(:developer_token_rejected),
    do:
      "Apple returned 401 for Strawberry’s developer token after several attempts. Retry verification."

  defp message(:user_authorization), do: "Apple rejected this grant. Try a new Apple sign-in."
  defp message(:invalid_user_token), do: "MusicKit did not return a usable Apple Music grant."
  defp message(:credential_encryption), do: "The Music encryption key is unavailable."
  defp message({:rate_limited, _seconds}), do: "Too many attempts. Try again shortly."

  defp message(_reason),
    do: "Strawberry could not verify Apple Music right now. Try again shortly."
end
