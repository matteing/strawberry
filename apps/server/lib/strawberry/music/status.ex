defmodule Strawberry.Music.Status do
  import Ecto.Query
  alias Strawberry.Music.{Account, DecoderCheck}
  alias Strawberry.Repo

  @owner_states [:needs_reauthorization, :signing_key_error, :configuration_error]

  def current do
    account = Repo.one!(from a in Account, select: map(a, [:status, :generation]))

    ids =
      Repo.all(
        from c in DecoderCheck,
          where: not is_nil(c.notice_id),
          order_by: c.name,
          select: c.notice_id
      )

    notices = Enum.map(ids, &notice/1)

    cond do
      account.status in @owner_states ->
        # Mint the same opaque ID while this connection generation is paused.
        key = StrawberryWeb.Endpoint.config(:secret_key_base)
        issue = "music/#{account.generation}/#{account.status}"
        id = :crypto.mac(:hmac, :sha256, key, issue) |> Base.url_encode64(padding: false)
        %{state: "paused", notices: [notice(id) | notices]}

      notices != [] ->
        %{state: "degraded", notices: notices}

      account.status == :degraded ->
        %{state: "retrying", notices: []}

      account.status == :disconnected ->
        %{state: "disconnected", notices: []}

      account.status == :scheduled ->
        %{state: "scheduled", notices: []}

      true ->
        %{state: "healthy", notices: []}
    end
  end

  defp notice(id),
    do: %{
      id: id,
      code: "owner_action_required",
      message: "Apple Music needs attention in the Strawberry backoffice."
    }
end
