defmodule Strawberry.Music.Status do
  import Ecto.Query
  alias Strawberry.Music.DecoderCheck
  alias Strawberry.Repo

  def current do
    ids =
      Repo.all(
        from c in DecoderCheck,
          where: not is_nil(c.notice_id),
          order_by: c.name,
          select: c.notice_id
      )

    notices = Enum.map(ids, &notice/1)

    %{state: if(notices == [], do: "healthy", else: "degraded"), notices: notices}
  end

  defp notice(id),
    do: %{
      id: id,
      code: "owner_action_required",
      message: "Apple Music needs attention in the Strawberry backoffice."
    }
end
