defmodule Strawberry.Muni do
  import Ecto.Query
  alias Strawberry.{Access, Repo}
  alias Strawberry.Muni.{Place, Commute, Grant}
  alias Strawberry.Accounts.{User, ApiKey}

  def places(user),
    do: Repo.all(from(p in owned(Place, user), where: not is_nil(p.role)), telemetry_event: nil)

  def commutes(user), do: Repo.all(owned(Commute, user))

  defp owned(schema, %User{enabled: true, role: :superuser, id: id}),
    do: from(r in schema, where: r.owner_id == ^id, order_by: [r.label, r.id])

  def set_location(%User{enabled: true, role: :superuser} = user, role, attrs)
      when role in ["home", "work"] do
    with {:ok, attrs} <- coordinates(attrs) do
      result =
        Repo.transact(fn ->
          lock_owner(user)

          place =
            Repo.get_by(owned(Place, user), [role: role], telemetry_event: nil) ||
              %Place{owner_id: user.id, role: role}

          with {:ok, _} <-
                 place
                 |> Place.changeset(Map.put(attrs, "label", String.capitalize(role)))
                 |> Repo.insert_or_update(telemetry_event: nil) do
            rebuild(user)
          end
        end)

      with {:ok, boards} <- result do
        Enum.each(boards, &refresh(&1.id))
        {:ok, boards}
      end
    end
  end

  # A previously named Home and Work can both be adopted without a saved board.
  def boards_for_locations(user, locations) do
    case commutes(user) do
      [] when map_size(locations) == 2 ->
        {:ok, boards} =
          Repo.transact(fn ->
            lock_owner(user)

            case commutes(user) do
              [] -> rebuild(user)
              boards -> {:ok, boards}
            end
          end)

        boards

      boards ->
        boards
    end
  end

  def remove_location(%User{enabled: true, role: :superuser} = user, role)
      when role in ["home", "work"] do
    {:ok, ids} =
      Repo.transact(fn ->
        lock_owner(user)
        {_, ids} = Repo.delete_all(from c in Commute, where: c.owner_id == ^user.id, select: c.id)
        Repo.delete_all(from p in Place, where: p.owner_id == ^user.id and p.role == ^role)
        {:ok, ids}
      end)

    Enum.each(ids, &refresh/1)
    :ok
  end

  defp coordinates(%{"mode" => "pin"} = attrs),
    do: {:ok, Map.take(attrs, ~w(latitude longitude street_address))}

  defp coordinates(%{"street_address" => address}) when is_binary(address) do
    address = String.trim(address)

    cond do
      address == "" ->
        {:error, :missing_address}

      byte_size(address) > 500 ->
        {:error, :invalid}

      true ->
        query =
          if String.contains?(address, ","), do: address, else: address <> ", San Francisco, CA"

        case Strawberry.Muni.Geocoder.search(query) do
          {:ok, [match]} ->
            {:ok,
             %{
               "latitude" => match.latitude,
               "longitude" => match.longitude,
               "street_address" => address
             }}

          {:ok, _} ->
            {:error, :no_match}

          error ->
            error
        end
    end
  end

  defp coordinates(_), do: {:error, :missing_address}

  defp rebuild(user) do
    case Map.new(places(user), &{&1.role, &1}) do
      %{"home" => home, "work" => work} ->
        with {:ok, first} <- plan_board(user, "To work", home, work),
             {:ok, second} <- plan_board(user, "To home", work, home),
             do: {:ok, [first, second]}

      _ ->
        {:ok, []}
    end
  end

  defp plan_board(user, label, origin, destination) do
    plan =
      case Strawberry.Muni.Planner.suggest(origin, destination) do
        {:ok, plan} -> plan
        {:error, :no_route} -> %{legs: [], buffer_minutes: nil}
      end

    save_board(
      user,
      Map.merge(plan, %{label: label, origin_id: origin.id, destination_id: destination.id})
    )
  end

  defp lock_owner(user),
    do: Repo.one!(from u in User, where: u.id == ^user.id, select: u.id, lock: "FOR UPDATE")

  defp save_board(user, plan) do
    row = Repo.get_by(owned(Commute, user), label: plan.label) || %Commute{owner_id: user.id}
    row |> Commute.changeset(plan) |> Repo.insert_or_update()
  end

  defp refresh(id), do: Phoenix.PubSub.broadcast(Strawberry.PubSub, topic(id), :refresh)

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
    with {:ok, key_id} <- Ecto.UUID.cast(key_id),
         {:ok, id} <- Ecto.UUID.cast(id),
         %Commute{} = c <- Repo.get(owned(Commute, user), id) do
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
