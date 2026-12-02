defmodule Strawberry.Muni do
  import Ecto.Query
  alias Strawberry.{Access, Repo}
  alias Strawberry.Muni.{Place, Commute, Grant}
  alias Strawberry.Accounts.{User, ApiKey}

  def places(user), do: Repo.all(owned(Place, user), telemetry_event: nil)
  def commutes(user), do: Repo.all(owned(Commute, user))

  defp owned(schema, %User{enabled: true, role: :superuser, id: id}),
    do: from(r in schema, where: r.owner_id == ^id, order_by: [r.label, r.id])

  def save(schema, user, id, attrs) when schema in [Place, Commute] do
    with {:ok, record} <- record(schema, user, id) do
      record |> schema.changeset(attrs) |> Repo.insert_or_update(telemetry_event: nil) |> notify()
    end
  end

  defp record(schema, %User{enabled: true, role: :superuser, id: owner}, nil),
    do: {:ok, struct(schema, owner_id: owner)}

  defp record(schema, user, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %{} = r <- Repo.get(owned(schema, user), id, telemetry_event: nil),
         do: {:ok, r},
         else: (_ -> {:error, :not_found})
  end

  def delete(schema, user, id) when schema in [Place, Commute] do
    with {:ok, r} <- record(schema, user, id) do
      r
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.foreign_key_constraint(:origin_id, name: :muni_commutes_origin_id_fkey)
      |> Ecto.Changeset.foreign_key_constraint(:destination_id,
        name: :muni_commutes_destination_id_fkey
      )
      |> Repo.delete(telemetry_event: nil)
      |> notify()
    end
  end

  defp notify({:ok, %Commute{id: id}} = result) do
    Phoenix.PubSub.broadcast(Strawberry.PubSub, topic(id), :refresh)
    result
  end

  defp notify(result), do: result

  def grant_ids(key_id),
    do: Repo.all(from g in Grant, where: g.key_id == ^key_id, select: g.commute_id)

  def grant(key, user, ids) when is_list(ids) do
    ids = Enum.uniq(ids)

    cond do
      ids == [] and "muni:read" not in key.scopes ->
        :ok

      ids == [] or "muni:read" not in key.scopes or
          not Enum.all?(ids, &match?({:ok, _}, Ecto.UUID.cast(&1))) ->
        {:error, :invalid_grants}

      true ->
        owned_ids =
          Repo.all(
            from c in owned(Commute, user), where: c.id in ^ids, select: c.id, lock: "FOR SHARE"
          )

        if length(owned_ids) == length(ids) do
          Repo.insert_all(Grant, Enum.map(ids, &%{commute_id: &1, key_id: key.id}))
          :ok
        else
          {:error, :invalid_grants}
        end
    end
  end

  def grant(_, _, _), do: {:error, :invalid_grants}

  def revoke_grant(user, key_id, id) do
    with {:ok, key_id} <- Ecto.UUID.cast(key_id), {:ok, c} <- record(Commute, user, id) do
      Repo.delete_all(from g in Grant, where: g.key_id == ^key_id and g.commute_id == ^c.id)
      Phoenix.PubSub.broadcast(Strawberry.PubSub, topic(c.id), :refresh)
      :ok
    else
      _ -> {:error, :not_found}
    end
  end

  def grants(user),
    do:
      Repo.all(
        from c in owned(Commute, user),
          join: g in Grant,
          on: g.commute_id == c.id,
          join: k in ApiKey,
          on: k.id == g.key_id and k.user_id == c.owner_id,
          where: is_nil(k.revoked_at),
          select: {c, k}
      )

  def topic(id), do: "private:muni:" <> id

  def readable(actor),
    do:
      from(c in Commute,
        join: g in Grant,
        on: g.commute_id == c.id,
        where: g.key_id == ^actor.key_id and c.owner_id == ^actor.user_id,
        order_by: [c.label, c.id]
      )

  def list(actor) do
    if Access.allowed?(actor, "muni", :list),
      do: {:ok, Repo.all(from c in readable(actor), select: map(c, [:id, :label]))},
      else: {:error, :forbidden}
  end

  def snapshot(actor, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         true <- Access.allowed?(actor, "muni", :arrivals, %{commute_id: id}),
         %Commute{} = c <- Repo.get(readable(actor), id) do
      {:ok, Strawberry.Muni.Feed.snapshot(c)}
    else
      _ -> {:error, :forbidden}
    end
  end
end
