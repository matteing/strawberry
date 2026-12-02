defmodule StrawberryWeb.MusicAdminController do
  use StrawberryWeb, :controller

  alias Strawberry.Music
  alias Strawberry.Music.{Connection, Credentials}

  plug :browser_actor
  plug :require_superuser

  defp browser_actor(%{assigns: %{actor: %Strawberry.Accounts.User{} = user}} = conn, _),
    do: conn |> assign(:current_user, user) |> put_resp_header("cache-control", "no-store")

  defp browser_actor(conn, _), do: conn

  def settings(conn, _) do
    account = Music.account(conn.assigns.current_user.id)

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

  def save_key(conn, params) do
    case Connection.replace_signing_key(conn.assigns.current_user, params) do
      {:ok, _} -> send_resp(conn, 204, "")
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  def index(conn, _params) do
    conn
    |> put_resp_header("referrer-policy", "strict-origin")
    |> show()
  end

  def history(conn, params) do
    case Music.history_page(Music.account(conn.assigns.current_user.id), params) do
      {:ok, page} -> render(conn, :history, page: page)
      {:error, :invalid_input} -> send_resp(conn, 422, "Invalid history cursor or limit")
    end
  end

  def signing_key(conn, _params), do: show_signing_key(conn)

  def begin_authorization(conn, _params) do
    begin_attempt(conn, StrawberryWeb.Endpoint.url())
  end

  defp begin_attempt(conn, origin) do
    case Connection.begin_authorization(conn.assigns.current_user, origin) do
      {:ok, attempt} -> json(conn, attempt)
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  def complete_authorization(conn, params) do
    case Connection.complete_authorization(
           conn.assigns.current_user,
           params["nonce"],
           params["music_user_token"]
         ) do
      :ok -> json(conn, %{status: "scheduled"})
      {:error, reason} -> auth_error(conn, reason)
    end
  end

  def replace_signing_key(conn, params) do
    with {:ok, pem} <- read_key(params["signing_key"]),
         {:ok, _account} <-
           Connection.replace_signing_key(
             conn.assigns.current_user,
             Map.put(params, "signing_key", pem)
           ) do
      conn
      |> put_flash(:info, "Apple verified the signing key.")
      |> redirect(to: ~p"/admin/music/connection")
    else
      {:error, reason} ->
        conn |> put_status(error_status(reason)) |> show_signing_key(message(reason))
    end
  end

  defp require_superuser(%{assigns: %{current_user: %{role: :superuser}}} = conn, _opts), do: conn

  defp require_superuser(conn, _opts) do
    conn |> send_resp(403, "Forbidden") |> halt()
  end

  defp read_key(%Plug.Upload{path: path}) do
    case File.open(path, [:read, :binary], &IO.binread(&1, 8193)) do
      {:ok, pem} when is_binary(pem) and byte_size(pem) in 1..8192 -> {:ok, pem}
      _ -> {:error, :invalid_signing_key}
    end
  end

  defp read_key(_upload), do: {:error, :invalid_signing_key}

  defp show(conn) do
    account = Music.account(conn.assigns.current_user.id)

    render(conn, :index,
      current_user: conn.assigns.current_user,
      account: account,
      encryption_ready: Credentials.configured?(),
      decoder_checks: Music.DecoderCheck.all(),
      playback: Music.current_playback(account),
      recent: get_in(account.recent || %{}, ["tracks"]) || [],
      error: nil,
      flash: conn.assigns.flash
    )
  end

  defp show_signing_key(conn, error \\ nil) do
    render(conn, :signing_key,
      current_user: conn.assigns.current_user,
      account: Music.account(conn.assigns.current_user.id),
      encryption_ready: Credentials.configured?(),
      error: error
    )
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
