defmodule Strawberry.Metrics do
  import Ecto.Query
  alias Strawberry.{Accounts.User, Repo}
  alias Strawberry.Metrics.{Host, Reading}

  def hosts(%User{id: owner}),
    do:
      Repo.all(
        from h in Host,
          where: h.user_id == ^owner,
          order_by: [h.namespace, h.name],
          select: map(h, [:id, :namespace, :name])
      )

  def host(owner, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Host{} = host <- Repo.get_by(Host, user_id: owner, id: uuid),
         do: {:ok, host},
         else: (_ -> {:error, :not_found})
  end

  def register(user, ns, name) do
    if valid_name?(ns) and valid_name?(name) do
      Repo.transact(fn ->
        Repo.one!(from u in User, where: u.id == ^user.id, lock: "FOR UPDATE")

        cond do
          Repo.exists?(
            from h in Host,
              where: h.user_id == ^user.id and h.namespace == ^ns and h.name == ^name
          ) ->
            {:error, :idempotency_conflict}

          Repo.aggregate(from(h in Host, where: h.user_id == ^user.id), :count) >= 64 ->
            {:error, :invalid_input}

          true ->
            Repo.insert(%Host{user_id: user.id, namespace: ns, name: name})
        end
      end)
    else
      {:error, :invalid_input}
    end
  end

  def key_binding(user, scopes, id) do
    if Enum.any?(scopes, &String.starts_with?(&1, "metrics:")) do
      case host(user.id, id) do
        {:ok, h} -> {:ok, h.id}
        _ -> {:error, :forbidden}
      end
    else
      if is_nil(id), do: {:ok, nil}, else: {:error, :invalid_input}
    end
  end

  defp valid_name?(s),
    do: is_binary(s) and byte_size(s) in 1..63 and Regex.match?(~r/\A[a-z][a-z0-9._-]*\z/, s)

  def topic(owner, id), do: "private:metrics:" <> owner <> ":" <> id

  def report(actor, %{"values" => values} = body)
      when is_map(values) and map_size(values) in 1..32 and map_size(body) == 1 do
    if Enum.all?(values, fn {k, v} -> valid_name?(k) and is_number(v) and abs(v) <= 1.0e100 end) do
      with {:ok, {h, rows}} <- Repo.transact(fn -> insert_batch(actor, values) end) do
        Phoenix.PubSub.broadcast(Strawberry.PubSub, topic(h.user_id, h.id), {:readings, rows})
        {:ok, rows}
      end
    else
      {:error, :invalid_input}
    end
  end

  def report(_, _), do: {:error, :invalid_input}

  defp insert_batch(actor, values) do
    h =
      Repo.one(
        from h in Host,
          where: h.user_id == ^actor.user_id and h.id == ^actor.metric_host_id,
          lock: "FOR UPDATE"
      )

    with %Host{} <- h,
         names = Enum.uniq(h.names ++ Map.keys(values)),
         true <- length(names) <= 64 do
      if names != h.names, do: Repo.update!(Ecto.Changeset.change(h, names: names))
      at = DateTime.utc_now(:microsecond)

      entries =
        Enum.map(values, fn {k, v} -> %{name: k, value: v * 1.0, at: at, host_id: h.id} end)

      {_, rows} = Repo.insert_all(Reading, entries, returning: [:id, :name, :value, :at])
      {:ok, {h, Enum.map(rows, &Map.take(&1, [:id, :name, :value, :at]))}}
    else
      _ -> {:error, :invalid_input}
    end
  end

  def recent(%Host{} = h) do
    from(r in Reading, where: r.host_id == ^h.id and r.at > ago(15, "minute"))
  end

  def snapshot(h),
    do:
      Repo.all(
        from r in recent(h),
          distinct: r.name,
          order_by: [asc: r.name, desc: r.id],
          select: map(r, [:id, :name, :value, :at])
      )

  def history(h, name, seconds) when is_integer(seconds) and seconds in 1..900 do
    if valid_name?(name) do
      rows =
        Repo.all(
          from r in recent(h),
            where: r.name == ^name and r.at > ago(^seconds, "second"),
            order_by: [desc: r.id],
            limit: 1000,
            select: map(r, [:id, :name, :value, :at])
        )

      {:ok, Enum.reverse(rows)}
    else
      {:error, :invalid_input}
    end
  end

  def prune, do: Repo.delete_all(from r in Reading, where: r.at <= ago(15, "minute"))
end
