defmodule Strawberry.Apps do
  @moduledoc """
  Installed app credentials and backoffice metadata.

  Apps without a custom backoffice path use the generic app screen. An icon is optional.
  """

  use StrawberryWeb, :verified_routes

  def installed do
    [
      %{
        id: "mailbox",
        name: "Mailbox",
        backoffice_path: fn -> ~p"/admin/mailbox" end,
        icon: "ink-mailbox",
        presets: [
          {"read_write", "Read and write", ~w(mailbox:read mailbox:write)},
          {"write_only", "Write only", ~w(mailbox:write)}
        ]
      },
      %{
        id: "music",
        name: "Music",
        status: &Strawberry.Music.Status.current/0,
        backoffice_path: fn -> ~p"/admin/music/connection" end,
        icon: "ink-music",
        presets: [
          {"read_write", "Read and write", ~w(music:read music:write)},
          {"write_only", "Write only", ~w(music:write)},
          {"website", "Website read only", ~w(music:public:read)}
        ]
      },
      %{
        id: "minecraft",
        name: "Minecraft",
        icon: "ink-minecraft",
        backoffice_path: fn -> ~p"/admin/minecraft" end,
        server_presets: ~w(reader writer),
        presets: [
          {"directory", "Server directory", ~w(minecraft:list)},
          {"reader", "Server reader", ~w(minecraft:read)},
          {"writer", "Server publisher", ~w(minecraft:write)}
        ]
      }
    ]
  end

  def fetch(id), do: Enum.find(installed(), &(&1.id == id))

  def backoffice_path(%{backoffice_path: path}), do: path.()
  def backoffice_path(%{id: id}), do: ~p"/admin/apps/#{id}"

  def grantable_scopes(%{role: :superuser}) do
    installed()
    |> Enum.flat_map(fn app -> Enum.flat_map(app.presets, fn {_, _, scopes} -> scopes end) end)
    |> Enum.uniq()
  end

  def grantable_scopes(%{role: :regular}), do: ~w(mailbox:read mailbox:write)

  def presets(user, app) do
    allowed = grantable_scopes(user)
    Enum.filter(app.presets, fn {_, _, scopes} -> Enum.all?(scopes, &(&1 in allowed)) end)
  end

  def with_presets(user, apps \\ installed()) do
    for app <- apps, presets = presets(user, app), presets != [], do: {app, presets}
  end

  def grant_options(user, apps) do
    for {app, presets} <- with_presets(user, apps),
        presets =
          Enum.reject(presets, fn {id, _, _} -> id in Map.get(app, :server_presets, []) end),
        presets != [] do
      {app.name, Enum.map(presets, fn {id, label, _} -> {label, "#{app.id}/#{id}"} end)}
    end
  end

  def access_label(scopes, apps) do
    sorted_scopes = Enum.sort(scopes)

    Enum.find_value(apps, Enum.join(scopes, ", "), fn app ->
      Enum.find_value(app.presets, fn {_id, label, preset_scopes} ->
        if sorted_scopes == Enum.sort(preset_scopes), do: "#{app.name} · #{label}"
      end)
    end)
  end

  def readable?(app, scopes), do: "#{app.id}:read" in scopes
end
