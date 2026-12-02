defmodule Strawberry.Minecraft do
  import Ecto.Query
  alias Strawberry.{Accounts, Repo}
  alias Strawberry.Accounts.{ApiKey, User}
  alias Strawberry.Minecraft.{LiveState, Server}

  def operator?(user),
    do:
      Repo.exists?(
        from u in User,
          where: u.id == ^user.id and u.enabled and u.role == :superuser
      )

  def servers(user), do: owned_servers(user.id)

  defp owned_servers(owner_id),
    do: Repo.all(from s in Server, where: s.owner_id == ^owner_id, order_by: [s.name, s.id])

  def directory(actor) do
    if Strawberry.Access.allowed?(actor, "minecraft", :list) do
      {:ok, Enum.map(owned_servers(actor.user_id), &directory_entry/1)}
    else
      {:error, :forbidden}
    end
  end

  defp directory_entry(server) do
    state = LiveState.read(server.id)
    snapshot = state.snapshot || %{}

    %{
      id: server.id,
      name: server.name,
      join_address: server.join_address,
      motd: snapshot["motd"],
      status: state.status,
      online: snapshot["online"],
      capacity: snapshot["capacity"]
    }
  end

  def update_address(user, id, address) do
    with true <- operator?(user), {:ok, server} <- fetch(user, id) do
      server |> Server.address_changeset(address) |> Repo.update()
    else
      _ -> {:error, :forbidden}
    end
  end

  def fetch(user, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Server{} = server <- Repo.get_by(Server, id: uuid, owner_id: user.id) do
      {:ok, server}
    else
      _ -> {:error, :not_found}
    end
  end

  def key_binding(owner, scopes, id) do
    if Enum.any?(scopes, &(&1 in ~w(minecraft:read minecraft:write))) do
      case fetch(owner, id) do
        {:ok, server} -> {:ok, server.id}
        _ -> {:error, :forbidden}
      end
    else
      if id in [nil, ""], do: {:ok, nil}, else: {:error, :invalid_binding}
    end
  end

  def keys(server),
    do:
      Repo.all(
        from k in ApiKey,
          where: k.minecraft_server_id == ^server.id,
          order_by: [desc: k.inserted_at, desc: k.id]
      )

  def create(user, name, lifetime) do
    Repo.transact(fn ->
      changes =
        %Server{owner_id: user.id}
        |> Ecto.Changeset.cast(%{name: name}, [:name])
        |> Ecto.Changeset.validate_required([:name])
        |> Ecto.Changeset.validate_length(:name, max: 64)

      with true <- operator?(user),
           {:ok, server} <- Repo.insert(changes),
           {:ok, {_key, token}} <- issue_writer(user, server, lifetime) do
        {:ok, {server, token}}
      else
        false -> {:error, :forbidden}
        error -> error
      end
    end)
  end

  def rotate(user, server, lifetime) do
    result =
      Repo.transact(fn ->
        with %Server{} = locked <-
               Repo.one(
                 from s in Server,
                   where:
                     s.id == ^server.id and
                       s.owner_id == ^user.id,
                   lock: "FOR UPDATE"
               ),
             true <- operator?(user) do
          writer =
            Repo.one(
              from k in ApiKey,
                where:
                  k.minecraft_server_id == ^locked.id and
                    "minecraft:write" in k.scopes and is_nil(k.revoked_at)
            )

          with :ok <- retire_writer(user, writer),
               {:ok, {_key, token}} <- replace_writer(user, locked, writer, lifetime) do
            {:ok, {writer, token}}
          end
        else
          _ -> {:error, :forbidden}
        end
      end)

    with {:ok, {old, token}} <- result do
      if old, do: Accounts.disconnect_key(old.id)
      {:ok, token}
    end
  end

  defp replace_writer(user, server, nil, lifetime), do: issue_writer(user, server, lifetime)

  defp replace_writer(user, server, old, lifetime) do
    Accounts.create_key(user, %{
      scopes: old.scopes,
      commute_ids: Strawberry.Muni.grant_ids(old.id),
      label: old.label,
      lifetime: lifetime,
      server_id: server.id
    })
  end

  defp retire_writer(_, nil), do: :ok

  defp retire_writer(user, key) do
    with {:ok, _} <- Accounts.mark_revoked(user, key.id), do: :ok
  end

  defp issue_writer(user, server, lifetime),
    do: Accounts.create_server_key(user, server, "writer", server.name <> " publisher", lifetime)

  def issue_reader(user, server, label, lifetime),
    do: Accounts.create_server_key(user, server, "reader", label, lifetime)

  def revoke_reader(user, server, id) do
    with true <- operator?(user) and user.id == server.owner_id,
         {:ok, uuid} <- Ecto.UUID.cast(id),
         %ApiKey{scopes: scopes} <-
           Repo.get_by(ApiKey, id: uuid, minecraft_server_id: server.id),
         true <- "minecraft:read" in scopes and "minecraft:write" not in scopes do
      Accounts.revoke_key(user, uuid)
    else
      _ -> {:error, :not_found}
    end
  end

  def authorize(actor, id, action) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         true <- Strawberry.Access.allowed?(actor, "minecraft", action, %{server_id: uuid}) do
      {:ok, uuid}
    else
      _ -> {:error, :forbidden}
    end
  end

  def report(id, %{"generation" => generation, "sequence" => sequence, "snapshot" => data})
      when is_integer(generation) and generation in 1..9_223_372_036_854_775_807 and
             is_integer(sequence) and sequence in 1..9_223_372_036_854_775_807 do
    publish(id, data, {generation, sequence})
  end

  def report(_, _), do: {:error, :invalid_input}

  def publish(id, data), do: publish(id, data, :legacy)

  defp publish(
         id,
         %{
           "version" => 1,
           "online" => n,
           "capacity" => cap,
           "tps" => tps,
           "world_time" => time,
           "interval_ticks" => interval
         } = data,
         order
       )
       when is_integer(n) and n >= 0 and is_integer(cap) and cap >= 0 and
              is_number(tps) and tps >= 0 and tps <= 20 and is_integer(time) and time in 0..23999 and
              is_integer(interval) and interval in 20..1200 do
    motd = Map.get(data, "motd")

    if is_nil(motd) or (is_binary(motd) and byte_size(motd) <= 4096) do
      LiveState.publish(
        id,
        Map.take(data, ~w(version online capacity tps world_time interval_ticks motd)),
        order
      )
    else
      {:error, :invalid_input}
    end
  end

  defp publish(_, _, _), do: {:error, :invalid_input}
end
