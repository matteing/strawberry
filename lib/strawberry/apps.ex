defmodule Strawberry.Apps do
  @moduledoc "The apps installed in this release and the credentials they accept."

  @apps [
    %{
      id: "mailbox",
      name: "Mailbox",
      presets: [
        {"read_write", "Read and write", ~w(mailbox:read mailbox:write)},
        {"write_only", "Write only", ~w(mailbox:write)}
      ]
    },
    %{
      id: "music",
      name: "Music",
      presets: [
        {"read_write", "Read and write", ~w(music:read music:write)},
        {"write_only", "Write only", ~w(music:write)},
        {"website", "Website read only", ~w(music:public:read)}
      ]
    }
  ]

  def installed, do: @apps
  def fetch(id), do: Enum.find(@apps, &(&1.id == id))

  def grantable_scopes(%{role: :superuser}) do
    Enum.flat_map(@apps, fn app -> Enum.flat_map(app.presets, fn {_, _, scopes} -> scopes end) end)
    |> Enum.uniq()
  end

  def grantable_scopes(%{role: :regular}), do: ~w(mailbox:read mailbox:write)

  def presets(user, app) do
    allowed = grantable_scopes(user)
    Enum.filter(app.presets, fn {_, _, scopes} -> Enum.all?(scopes, &(&1 in allowed)) end)
  end

  def readable?(app, scopes) do
    "#{app.id}:read" in scopes or
      (app.id == "music" and "music:public:read" in scopes)
  end
end
