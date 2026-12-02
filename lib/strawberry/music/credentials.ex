defmodule Strawberry.Music.Credentials do
  @moduledoc "Protect Apple credentials stored in PostgreSQL."

  @nonce_bytes 12
  @tag_bytes 16

  def configured? do
    match?({:ok, _, _}, active_key())
  end

  def encrypt(purpose, value) do
    with {:ok, version, key} <- active_key() do
      nonce = :crypto.strong_rand_bytes(@nonce_bytes)

      {ciphertext, tag} =
        :crypto.crypto_one_time_aead(:aes_256_gcm, key, nonce, value, aad(purpose, version), true)

      {:ok, <<version::32, nonce::binary, tag::binary, ciphertext::binary>>}
    end
  end

  def decrypt(
        purpose,
        <<version::32, nonce::binary-size(@nonce_bytes), tag::binary-size(@tag_bytes),
          ciphertext::binary>>
      ) do
    with {:ok, key} <- Map.fetch(keys(), version),
         plaintext when is_binary(plaintext) <-
           :crypto.crypto_one_time_aead(
             :aes_256_gcm,
             key,
             nonce,
             ciphertext,
             aad(purpose, version),
             tag,
             false
           ) do
      {:ok, plaintext}
    else
      _ -> {:error, :credential_encryption}
    end
  end

  def decrypt(_purpose, _value), do: {:error, :credential_encryption}

  defp aad(purpose, version), do: "strawberry:music:#{purpose}:#{version}"

  defp active_key do
    case Enum.max_by(keys(), fn {version, _key} -> version end, fn -> nil end) do
      {version, key} -> {:ok, version, key}
      nil -> {:error, :credential_encryption}
    end
  end

  defp keys, do: Application.get_env(:strawberry, :music_encryption_keys, %{})
end
