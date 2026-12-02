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
        policy: Strawberry.Mailbox.Policy,
        scopes: ~w(mailbox:read mailbox:write),
        roles: [:superuser, :regular],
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
        policy: Strawberry.Music.Policy,
        scopes: ~w(music:read music:write music:public:read),
        roles: [:superuser],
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
        policy: Strawberry.Minecraft.Policy,
        scopes: ~w(minecraft:list minecraft:read minecraft:write),
        roles: [:superuser],
        icon: "ink-minecraft",
        backoffice_path: fn -> ~p"/admin/minecraft" end,
        binding: :minecraft_server_id,
        presets: [
          {"directory", "Server directory", ~w(minecraft:list)},
          {"reader", "Server reader", ~w(minecraft:read)},
          {"writer", "Server publisher", ~w(minecraft:write)}
        ]
      },
      %{
        id: "muni",
        name: "Muni",
        policy: Strawberry.Muni.Policy,
        scopes: ~w(muni:read),
        roles: [:superuser],
        backoffice_path: fn -> ~p"/admin/muni" end,
        icon: "ink-muni",
        presets: []
      }
    ]
  end

  def fetch(id), do: Enum.find(installed(), &(&1.id == id))

  def backoffice_path(%{backoffice_path: path}), do: path.()
  def backoffice_path(%{id: id}), do: ~p"/admin/apps/#{id}"

  def visible_to(%{role: role}, apps \\ installed()), do: Enum.filter(apps, &(role in &1.roles))

  def grantable_scopes(user), do: user |> visible_to() |> Enum.flat_map(& &1.scopes)

  def access_label(scopes, apps) do
    sorted_scopes = Enum.sort(scopes)

    Enum.find_value(apps, Enum.join(scopes, ", "), fn app ->
      Enum.find_value(Map.get(app, :presets, []), fn {_id, label, preset_scopes} ->
        if sorted_scopes == Enum.sort(preset_scopes), do: "#{app.name} · #{label}"
      end)
    end)
  end
end
