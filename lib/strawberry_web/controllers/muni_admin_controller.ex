defmodule StrawberryWeb.MuniAdminController do
  use StrawberryWeb, :controller
  alias Strawberry.Muni
  alias Strawberry.Muni.Place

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

  def commute(conn, %{"home_id" => home, "work_id" => work}) do
    case Muni.configure(conn.assigns.current_user, home, work) do
      {:ok, _} ->
        redirect(put_flash(conn, :info, "Both commute directions saved."), to: ~p"/admin/muni")

      {:error, :no_route} ->
        redirect(
          put_flash(
            conn,
            :error,
            "No Metro route found for both directions within walking range."
          ),
          to: ~p"/admin/muni"
        )

      _ ->
        redirect(put_flash(conn, :error, "Choose two different saved places."),
          to: ~p"/admin/muni"
        )
    end
  end

  def commute(conn, _), do: finish(conn, {:error, :invalid_places})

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

  def clear(conn, _), do: finish(conn, Muni.clear(conn.assigns.current_user))

  def remove_grant(conn, %{"id" => id, "key" => key}),
    do: finish(conn, Muni.revoke_grant(conn.assigns.current_user, key, id))

  defp finish(conn, {:error, _}),
    do:
      redirect(put_flash(conn, :error, "Check the place, coordinates, and platform selections."),
        to: ~p"/admin/muni"
      )

  defp finish(conn, _), do: redirect(conn, to: ~p"/admin/muni")
end
