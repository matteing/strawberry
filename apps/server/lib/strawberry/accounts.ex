defmodule Strawberry.Accounts do
  import Ecto.Query

  alias Strawberry.{Apps, Repo}
  alias Strawberry.Accounts.{ApiKey, KeyEvent, Session, User}

  def bootstrap_user(role, username, password) when role in [:superuser, :regular] do
    %User{role: role}
    |> User.credentials(username, password)
    |> Repo.insert()
  end

  def authenticate_user(username, password)
      when is_binary(username) and byte_size(username) <= 64 and is_binary(password) and
             byte_size(password) <= 72 do
    username = String.downcase(String.trim(username))

    case Repo.get_by(User, username: username, enabled: true) do
      %User{} = user ->
        if Bcrypt.verify_pass(password, user.password_hash), do: {:ok, user}, else: :error

      nil ->
        Bcrypt.no_user_verify()
    end
  end

  def authenticate_user(_, _), do: :error

  def create_session(%User{id: user_id}) do
    token = random_token(32)

    %Session{user_id: user_id, digest: digest(token), expires_at: DateTime.add(now(), 12, :hour)}
    |> Repo.insert!()

    token
  end

  def session_user(token) do
    case active_session(token) do
      {user, _expires_at} -> user
      nil -> nil
    end
  end

  def active_session(token) when is_binary(token) do
    current_time = now()
    token_digest = digest(token)

    Repo.one(
      from session in Session,
        join: user in assoc(session, :user),
        where:
          session.digest == ^token_digest and session.expires_at > ^current_time and user.enabled,
        select: {user, session.expires_at}
    )
  end

  def active_session(_), do: nil

  def session_socket_id(token), do: session_topic(digest(token))

  def delete_session(token) when is_binary(token) do
    token_digest = digest(token)
    Repo.delete_all(from session in Session, where: session.digest == ^token_digest)
    disconnect(session_topic(token_digest))
  end

  def delete_session(_), do: :ok

  def disable_user(user), do: update_access(user, enabled: false)

  def change_role(user, role) when role in [:regular, :superuser],
    do: update_access(user, role: role)

  defp update_access(%User{id: user_id}, changes) do
    result =
      Repo.transact(fn ->
        {count, _} =
          Repo.update_all(from(user in User, where: user.id == ^user_id), set: changes)

        if count == 1 do
          if changes[:enabled] == false or changes[:role] == :regular do
            Strawberry.Music.suspend_owner(user_id)
          end

          {_, digests} =
            Repo.delete_all(
              from session in Session, where: session.user_id == ^user_id, select: session.digest
            )

          keys = Repo.all(from key in ApiKey, where: key.user_id == ^user_id, select: key.id)
          {:ok, {digests, keys}}
        else
          {:error, :not_found}
        end
      end)

    with {:ok, {digests, keys}} <- result do
      Enum.each(digests, &disconnect(session_topic(&1)))
      Enum.each(keys, &disconnect(socket_id(&1)))
      :ok
    end
  end

  def list_keys(%User{id: user_id}) do
    Repo.all(
      from key in ApiKey,
        where: key.user_id == ^user_id,
        order_by: [desc: key.inserted_at, desc: key.id]
    )
  end

  # Older clients and the Minecraft provisioning flow use named presets.
  def create_key(user, app, preset, label, lifetime),
    do: create_preset_key(user, app, preset, label, lifetime, nil)

  def create_server_key(user, %Strawberry.Minecraft.Server{id: id}, preset, label, lifetime),
    do: create_preset_key(user, "minecraft", preset, label, lifetime, id)

  defp create_preset_key(user, app, preset, label, lifetime, server_id) do
    with %{presets: presets} <- Apps.fetch(app),
         {_, _, scopes} <- List.keyfind(presets, preset, 0) do
      create_key(user, %{scopes: scopes, label: label, lifetime: lifetime, server_id: server_id})
    else
      _ -> {:error, :forbidden}
    end
  end

  @doc "Issues one owner-bound key for an explicit set of scopes, atomically recording its creation."
  def create_key(
        %User{id: owner_id},
        %{scopes: requested, label: label, lifetime: lifetime} = attrs
      ) do
    Repo.transact(fn ->
      with %User{} = owner <-
             Repo.one(from u in User, where: u.id == ^owner_id and u.enabled, lock: "FOR SHARE"),
           {:ok, scopes} <- validate_scopes(owner, requested),
           {:ok, server_id} <-
             Strawberry.Minecraft.key_binding(owner, scopes, Map.get(attrs, :server_id)),
           {:ok, metric_host_id} <-
             Strawberry.Metrics.key_binding(owner, scopes, Map.get(attrs, :metric_host_id)),
           {:ok, expires_at} <- key_expiry(lifetime) do
        prefix = random_token(9)
        token = "stb_#{prefix}.#{random_token(32)}"

        key = %ApiKey{
          user_id: owner.id,
          scopes: scopes,
          metric_host_id: metric_host_id,
          minecraft_server_id: server_id,
          prefix: prefix,
          digest: digest(token),
          expires_at: expires_at
        }

        with {:ok, key} <- Repo.insert(ApiKey.changeset(key, label)),
             :ok <- Strawberry.Muni.grant(key, owner, Map.get(attrs, :commute_ids, [])),
             {:ok, _event} <- audit_key(key, owner, :created) do
          {:ok, {key, token}}
        end
      else
        nil -> {:error, :forbidden}
        {:error, _} = error -> error
      end
    end)
  end

  defp validate_scopes(owner, [_ | _] = requested) do
    allowed = Apps.grantable_scopes(owner)

    if Enum.all?(requested, &(&1 in allowed)),
      do: {:ok, requested |> Enum.uniq() |> Enum.sort()},
      else: {:error, :forbidden}
  end

  defp validate_scopes(_, _), do: {:error, :invalid_scopes}

  def revoke_key(%User{} = user, id) do
    with {:ok, key} <- Repo.transact(fn -> mark_revoked(user, id) end) do
      disconnect_key(key.id)
    end
  end

  # The caller owns the transaction and sends the disconnect after commit.
  def mark_revoked(%User{id: user_id} = user, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %ApiKey{} = key <-
           Repo.one(
             from k in ApiKey, where: k.id == ^uuid and k.user_id == ^user_id, lock: "FOR UPDATE"
           ) do
      if key.revoked_at do
        {:ok, key}
      else
        with {:ok, revoked} <- Repo.update(Ecto.Changeset.change(key, revoked_at: now())),
             {:ok, _event} <- audit_key(revoked, user, :revoked) do
          {:ok, revoked}
        end
      end
    else
      _ -> {:error, :not_found}
    end
  end

  def disconnect_key(id), do: disconnect(socket_id(id))

  def authenticate_key(<<"stb_", prefix::binary-size(12), ".", secret::binary-size(43)>> = token) do
    with {:ok, _} <- Base.url_decode64(prefix, padding: false),
         {:ok, _} <- Base.url_decode64(secret, padding: false),
         {%ApiKey{} = key, user} <- active_key(from key in ApiKey, where: key.prefix == ^prefix),
         true <- Plug.Crypto.secure_compare(key.digest, digest(token)) do
      {:ok, actor(key, user)}
    else
      _ -> :error
    end
  end

  def authenticate_key(_), do: :error

  def refresh_key(key_id) do
    case active_key(from key in ApiKey, where: key.id == ^key_id) do
      {key, user} -> {:ok, actor(key, user)}
      nil -> :error
    end
  end

  def socket_id(key_id), do: "api_key:#{key_id}"

  defp active_key(query) do
    current_time = now()

    Repo.one(
      from key in query,
        join: user in assoc(key, :user),
        where:
          is_nil(key.revoked_at) and (is_nil(key.expires_at) or key.expires_at > ^current_time) and
            user.enabled,
        select: {key, user}
    )
  end

  defp actor(key, user) do
    allowed = Apps.grantable_scopes(user)

    %{
      user_id: user.id,
      key_id: key.id,
      metric_host_id: key.metric_host_id,
      minecraft_server_id: key.minecraft_server_id,
      scopes: Enum.filter(key.scopes, &(&1 in allowed)),
      expires_at: key.expires_at
    }
  end

  defp session_topic(token_digest), do: "backoffice_session:" <> Base.url_encode64(token_digest)
  defp disconnect(topic), do: StrawberryWeb.Endpoint.broadcast(topic, "disconnect", %{})

  defp audit_key(key, user, action) do
    Repo.insert(%KeyEvent{api_key_id: key.id, actor_id: user.id, action: action})
  end

  defp key_expiry("never"), do: {:ok, nil}
  defp key_expiry("30"), do: {:ok, DateTime.add(now(), 30, :day)}
  defp key_expiry("90"), do: {:ok, DateTime.add(now(), 90, :day)}
  defp key_expiry(_), do: {:error, :invalid_expiry}

  defp now, do: DateTime.utc_now(:second)
  defp digest(token), do: :crypto.hash(:sha256, token)

  defp random_token(bytes),
    do: Base.url_encode64(:crypto.strong_rand_bytes(bytes), padding: false)
end
