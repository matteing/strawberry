defmodule StrawberryWeb.BrowserSettingsController do
  use StrawberryWeb, :controller
  alias Strawberry.{Minecraft, Muni, Mailbox, Music}

  plug :operator
  defp operator(%{assigns: %{actor: %{role: :superuser}}} = conn, _), do: conn
  defp operator(conn, _), do: conn |> send_resp(403, "") |> halt()

  def muni(conn, _) do
    user = conn.assigns.actor

    places =
      Enum.map(Muni.places(user), &Map.take(&1, [:role, :street_address, :latitude, :longitude]))

    grants =
      for {c, k} <- Muni.grants(user),
          do: %{commute: c.label, label: k.label, id: c.id, key: k.id}

    json(conn, %{places: places, grants: grants})
  end

  def location(conn, %{"role" => role} = attrs) when role in ["home", "work"] do
    case Muni.set_location(conn.assigns.actor, role, attrs) do
      {:ok, _} -> send_resp(conn, 204, "")
      {:error, :unavailable} -> send_resp(conn, 503, "")
      _ -> send_resp(conn, 422, "")
    end
  end

  def location(conn, _), do: send_resp(conn, 422, "")

  def remove(conn, %{"role" => role}) when role in ["home", "work"] do
    :ok = Muni.remove_location(conn.assigns.actor, role)
    send_resp(conn, 204, "")
  end

  def remove(conn, _), do: send_resp(conn, 422, "")

  def ungrant(conn, %{"id" => id, "key" => key}) do
    result(conn, Muni.revoke_grant(conn.assigns.actor, key, id))
  end

  def servers(conn, _) do
    servers =
      for s <- Minecraft.servers(conn.assigns.actor) do
        readers =
          for k <- Minecraft.keys(s),
              is_nil(k.revoked_at) and "minecraft:read" in k.scopes and
                "minecraft:write" not in k.scopes,
              do: Map.take(k, [:id, :label])

        Map.put(Map.take(s, [:id, :name, :join_address]), :readers, readers)
      end

    json(conn, %{servers: servers})
  end

  def register(conn, %{"name" => name, "lifetime" => ttl}) when is_binary(name) do
    case Minecraft.create(conn.assigns.actor, name, ttl) do
      {:ok, {s, token}} -> config(conn, s, token)
      _ -> send_resp(conn, 422, "")
    end
  end

  def register(conn, _), do: send_resp(conn, 422, "")

  def server(conn, %{"id" => id} = p) do
    user = conn.assigns.actor

    with {:ok, s} <- Minecraft.fetch(user, id) do
      case p do
        %{"action" => "address", "join_address" => addr} when is_binary(addr) ->
          result(conn, Minecraft.update_address(user, id, addr))

        %{"action" => "rotate", "lifetime" => ttl} ->
          case Minecraft.rotate(user, s, ttl) do
            {:ok, token} -> config(conn, s, token)
            _ -> send_resp(conn, 422, "")
          end

        %{"action" => "reader", "lifetime" => ttl, "label" => label} when is_binary(label) ->
          case Minecraft.issue_reader(user, s, label, ttl) do
            {:ok, {_, token}} -> json(conn, %{secret: token})
            _ -> send_resp(conn, 422, "")
          end

        %{"action" => "revoke", "key" => key} ->
          result(conn, Minecraft.revoke_reader(user, s, key))

        _ ->
          send_resp(conn, 422, "")
      end
    else
      _ -> send_resp(conn, 404, "")
    end
  end

  defp config(conn, s, token),
    do:
      json(conn, %{
        secret:
          "endpoint: #{StrawberryWeb.Endpoint.url()}\nserver-id: #{s.id}\nwriter-key: #{token}\ninterval-ticks: 20"
      })

  defp result(conn, :ok), do: send_resp(conn, 204, "")
  defp result(conn, {:ok, _}), do: send_resp(conn, 204, "")
  defp result(conn, {:error, :not_found}), do: send_resp(conn, 404, "")
  defp result(conn, _), do: send_resp(conn, 422, "")

  def phrases(conn, _) do
    {:ok, rows} = Mailbox.catalog(conn.assigns.actor)
    json(conn, %{phrases: Enum.map(rows, &Map.take(&1, [:id, :text, :retired_at]))})
  end

  def phrase(conn, %{"text" => text} = p) when is_binary(text),
    do: result(conn, Mailbox.save_phrase(conn.assigns.actor, p["id"], text))

  def phrase(conn, _), do: send_resp(conn, 422, "")
  def retire(conn, %{"id" => id}), do: result(conn, Mailbox.retire_phrase(conn.assigns.actor, id))

  def history(conn, params) do
    case Music.history_page(Music.account(conn.assigns.actor.id), params) do
      {:ok, page} -> json(conn, page)
      _ -> send_resp(conn, 422, "")
    end
  end
end
