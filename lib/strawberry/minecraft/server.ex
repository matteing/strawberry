defmodule Strawberry.Minecraft.Server do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "minecraft_servers" do
    field :owner_id, :binary_id
    field :name, :string
  end
end
