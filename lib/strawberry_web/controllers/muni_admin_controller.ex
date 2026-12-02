defmodule StrawberryWeb.MuniAdminController do
  use StrawberryWeb, :controller
  alias Strawberry.Muni
  alias Strawberry.Muni.{Place, Commute}

  def address_search(conn, %{"street_address" => address}) when is_binary(address) do
    case Muni.Geocoder.search(String.trim(address)) do
      {:ok, matches} ->
        json(conn, %{matches: matches})

      {:error, :invalid} ->
        conn |> put_status(:unprocessable_entity) |> json(%{error: "Enter a street address."})

      {:error, :unavailable} ->
        conn
        |> put_status(:service_unavailable)
        |> json(%{error: "Address search is unavailable. Drop a pin or enter coordinates."})
    end
  end

  def address_search(conn, _), do: address_search(conn, %{"street_address" => ""})

  def place(conn, %{"place" => attrs} = params),
    do: finish(conn, Muni.save(Place, conn.assigns.current_user, params["record_id"], attrs))

  def commute(conn, %{"commute" => attrs} = params) do
    legs =
      for {platform, i} <- Enum.with_index(List.wrap(params["platform"])), platform != "" do
        case String.split(platform, "/", parts: 2) do
          [route, code] ->
            %{
              "route" => route,
              "code" => code,
              "alight" => Enum.at(List.wrap(params["alight"]), i),
              "direction" => Enum.at(List.wrap(params["direction"]), i)
            }

          _ ->
            %{}
        end
      end

    finish(
      conn,
      Muni.save(
        Commute,
        conn.assigns.current_user,
        params["record_id"],
        Map.put(attrs, "legs", legs)
      )
    )
  end

  def delete_place(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    case Muni.delete(Place, user, id) do
      {:error, %Ecto.Changeset{}} ->
        labels = for c <- Muni.commutes(user), id in [c.origin_id, c.destination_id], do: c.label

        redirect(
          put_flash(
            conn,
            :error,
            "Change the places on these commutes first: " <> Enum.join(labels, ", ")
          ),
          to: ~p"/admin/muni"
        )

      result ->
        finish(conn, result)
    end
  end

  def delete_commute(conn, %{"id" => id}),
    do: finish(conn, Muni.delete(Commute, conn.assigns.current_user, id))

  def remove_grant(conn, %{"id" => id, "key" => key}),
    do: finish(conn, Muni.revoke_grant(conn.assigns.current_user, key, id))

  defp finish(conn, {:error, _}),
    do:
      redirect(put_flash(conn, :error, "Check the place, coordinates, and platform selections."),
        to: ~p"/admin/muni"
      )

  defp finish(conn, _), do: redirect(conn, to: ~p"/admin/muni")
end
