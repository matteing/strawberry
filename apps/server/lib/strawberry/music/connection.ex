defmodule Strawberry.Music.Connection do
  alias Strawberry.{Accounts, Music, RateLimit, Repo}
  alias Strawberry.Accounts.User
  alias Strawberry.Music.{AppleClient, Credentials, Playback}

  @nonce_lifetime 300

  def signing_key(nil), do: {:error, :forbidden}

  def signing_key(account) do
    with {:ok, pem} <- Credentials.decrypt(:signing_key, account.signing_key) do
      {:ok, %{team_id: account.team_id, key_id: account.key_id, pem: pem}}
    end
  end

  def begin_authorization(%User{role: :superuser, enabled: true} = user, origin) do
    Repo.transact(fn ->
      account = Music.lock_account(Music.account(user.id).id)

      with {:ok, signing_key} <- signing_key(account),
           {:ok, developer_token} <- AppleClient.developer_token(signing_key, origin) do
        nonce = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
        expires_at = DateTime.add(DateTime.utc_now(), @nonce_lifetime, :second)

        attrs = %{
          authorization_digest: digest(nonce),
          authorization_user_id: user.id,
          authorization_expires_at: expires_at,
          authorization_completed_at: nil
        }

        with {:ok, _account} <- update(account, attrs) do
          {:ok,
           %{
             nonce: nonce,
             developer_token: developer_token,
             expires_at: expires_at,
             expires_in: @nonce_lifetime
           }}
        end
      end
    end)
  end

  def begin_authorization(_user, _origin), do: {:error, :forbidden}

  def complete_authorization(%User{role: :superuser, enabled: true} = user, nonce, token) do
    account = Music.account(user.id)

    case attempt_status(account, user, nonce) do
      :complete -> :ok
      :pending -> verify_and_connect(account, user, nonce, token)
      :invalid -> {:error, :stale_attempt}
    end
  end

  def complete_authorization(_user, _nonce, _token), do: {:error, :forbidden}

  def replace_signing_key(%User{role: :superuser, enabled: true} = user, attrs) do
    account = Music.account(user.id)

    with :ok <- RateLimit.check(:music_key_rotation, user.id),
         {:ok, %{id: id}} when id == user.id <-
           Accounts.authenticate_user(user.username, attrs["password"]),
         {:ok, candidate} <- signing_candidate(attrs),
         :ok <- AppleClient.verify_signing_key(candidate),
         {:ok, encrypted} <- Credentials.encrypt(:signing_key, candidate.pem) do
      activate_signing_key(account.id, account.credential_revision, candidate, encrypted)
    else
      :error -> {:error, :incorrect_password}
      {:ok, _user} -> {:error, :incorrect_password}
      {:limited, seconds} -> {:error, {:rate_limited, seconds}}
      {:error, _reason} = error -> error
    end
  end

  def replace_signing_key(_user, _attrs), do: {:error, :forbidden}

  defp verify_and_connect(account, user, nonce, token) do
    with :ok <- validate_token(token),
         {:ok, signing_key} <- signing_key(account),
         {:ok, _tracks} <- AppleClient.recent_tracks(signing_key, token),
         {:ok, encrypted} <- Credentials.encrypt(:user_token, token) do
      commit_connection(account.credential_revision, user, nonce, encrypted)
    end
  end

  defp commit_connection(expected_revision, user, nonce, encrypted) do
    case Repo.transact(fn ->
           account = Music.lock_account(Music.account(user.id).id)

           case attempt_status(account, user, nonce) do
             :complete ->
               {:ok, account}

             :pending when account.credential_revision == expected_revision ->
               now = DateTime.utc_now()

               changes =
                 Map.merge(reset_playback(), %{
                   status: :scheduled,
                   user_token: encrypted,
                   verified_at: now,
                   authorization_completed_at: now,
                   credential_revision: account.credential_revision + 1
                 })

               Music.schedule_poll(account, changes, now)

             _ ->
               {:error, :stale_attempt}
           end
         end) do
      {:ok, _account} -> :ok
      {:error, _reason} = error -> error
    end
  end

  defp activate_signing_key(id, expected_revision, candidate, encrypted) do
    Repo.transact(fn ->
      account = Music.lock_account(id)

      if account && account.credential_revision == expected_revision do
        restore_poller_with_key(account, candidate, encrypted)
      else
        {:error, :stale_attempt}
      end
    end)
  end

  defp restore_poller_with_key(account, candidate, encrypted) do
    changes =
      Map.merge(reset_playback(), %{
        team_id: candidate.team_id,
        key_id: candidate.key_id,
        signing_key: encrypted,
        credential_revision: account.credential_revision + 1,
        authorization_digest: nil,
        authorization_user_id: nil,
        authorization_expires_at: nil,
        authorization_completed_at: nil
      })

    if account.team_id == candidate.team_id and account.user_token do
      Music.schedule_poll(account, Map.put(changes, :status, :scheduled), DateTime.utc_now())
    else
      Music.update_account(
        account,
        Map.merge(changes, %{
          status: :needs_reauthorization,
          user_token: nil,
          verified_at: nil,
          pending_job_id: nil,
          next_due_at: nil,
          generation: account.generation + 1
        })
      )
    end
  end

  defp reset_playback() do
    Map.merge(Playback.clear(), %{
      boot_id: nil,
      head_key: nil,
      last_error: nil
    })
  end

  defp attempt_status(%{} = account, user, nonce)
       when is_binary(nonce) and byte_size(nonce) == 43 do
    cond do
      account.authorization_user_id != user.id or is_nil(account.authorization_digest) ->
        :invalid

      not Plug.Crypto.secure_compare(account.authorization_digest, digest(nonce)) ->
        :invalid

      DateTime.compare(account.authorization_expires_at, DateTime.utc_now()) != :gt ->
        :invalid

      account.authorization_completed_at ->
        :complete

      true ->
        :pending
    end
  end

  defp attempt_status(_account, _user, _nonce), do: :invalid

  defp signing_candidate(%{"team_id" => team, "key_id" => key, "signing_key" => pem})
       when is_binary(team) and is_binary(key) and is_binary(pem) and byte_size(pem) in 1..8192 do
    team_id = String.trim(team)
    key_id = String.trim(key)

    if Regex.match?(~r/\A[A-Z0-9]{10}\z/, team_id) and Regex.match?(~r/\A[A-Z0-9]{10}\z/, key_id) do
      {:ok, %{team_id: team_id, key_id: key_id, pem: pem}}
    else
      {:error, :invalid_signing_key}
    end
  end

  defp signing_candidate(_attrs), do: {:error, :invalid_signing_key}

  defp validate_token(token) when is_binary(token) and byte_size(token) in 1..8192 do
    if Regex.match?(~r/\A[!-~]+\z/, token), do: :ok, else: {:error, :invalid_user_token}
  end

  defp validate_token(_token), do: {:error, :invalid_user_token}

  defp digest(nonce), do: :crypto.hash(:sha256, nonce)
  defp update(account, attrs), do: Repo.update(Ecto.Changeset.change(account, attrs))
end
