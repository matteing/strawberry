defmodule Strawberry.Minecraft.Server do
  use Ecto.Schema

  import Ecto.Changeset

  # A join target is a DNS name or IP literal, optionally followed by a port.
  @label ~r/\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/i
  def address_changeset(server, address) do
    server
    |> cast(%{join_address: address}, [:join_address])
    |> validate_length(:join_address, max: 255)
    |> validate_change(:join_address, fn field, value ->
      if valid_address?(value), do: [], else: [{field, "enter a host and optional port"}]
    end)
  end

  defp valid_address?(value) do
    with %URI{host: host, port: port} when is_binary(host) <- URI.parse("//" <> value),
         true <- is_nil(port) or port in 1..65535 do
      case :inet.parse_address(String.to_charlist(host)) do
        {:ok, ip} when tuple_size(ip) == 8 ->
          value == authority("[" <> host <> "]", port)

        _ ->
          value == authority(host, port) and
            Enum.all?(String.split(host, "."), &Regex.match?(@label, &1))
      end
    else
      _ -> false
    end
  end

  defp authority(host, nil), do: host
  defp authority(host, port), do: host <> ":" <> Integer.to_string(port)

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "minecraft_servers" do
    field :owner_id, :binary_id
    field :name, :string
    field :report_generation, :integer, default: 0
    field :report_sequence, :integer, default: 0
    field :join_address, :string
  end
end
