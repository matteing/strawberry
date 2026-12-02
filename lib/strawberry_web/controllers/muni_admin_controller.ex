defmodule StrawberryWeb.MuniAdminController do
  use StrawberryWeb, :controller
  alias Strawberry.Muni

  # Native form fallback before LiveView connects.
  def save_location(conn, %{"role" => role, "place" => attrs})
      when role in ["home", "work"] and is_map(attrs) do
    attrs = if attrs["street_address"] in [nil, ""], do: attrs, else: Map.delete(attrs, "mode")

    case Muni.set_location(conn.assigns.current_user, role, attrs) do
      {:ok, _} ->
        redirect(put_flash(conn, :info, String.capitalize(role) <> " saved."),
          to: ~p"/admin/muni"
        )

      _ ->
        redirect(put_flash(conn, :error, "Check the address or choose a point on the map."),
          to: ~p"/admin/muni"
        )
    end
  end

  def save_location(conn, _), do: send_resp(conn, 422, "Invalid location")

  def remove_grant(conn, %{"id" => id, "key" => key}) do
    case Muni.revoke_grant(conn.assigns.current_user, key, id) do
      :ok -> redirect(conn, to: ~p"/admin/muni")
      _ -> redirect(put_flash(conn, :error, "Grant not found."), to: ~p"/admin/muni")
    end
  end
end
