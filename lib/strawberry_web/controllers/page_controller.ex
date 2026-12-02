defmodule StrawberryWeb.PageController do
  use StrawberryWeb, :controller

  @quotes [
    %{
      text:
        "Don’t lament so much about how your career is going to turn out. You don’t have a career. You have a life. Do the work. Keep the faith. Be true blue. You are a writer because you write. Keep writing and quit your bitching. Your book has a birthday. You don’t know what it is yet.",
      source: "https://therumpus.net/2011/02/10/dear-sugar-the-rumpus-advice-column-64/"
    },
    %{
      text: "I’ll never know and neither will you of the life you don’t choose.",
      source:
        "https://therumpus.net/2011/04/21/dear-sugar-the-rumpus-advice-column-71-the-ghost-ship-that-didnt-carry-us/"
    },
    %{
      text:
        "kindness is a virtue, and niceness isn't always kindness. be kind and spread joy. be true blue.",
      source: nil
    }
  ]

  def home(conn, _params) do
    index = rem(get_session(conn, :home_quote_index) || 0, length(@quotes))

    conn
    |> put_session(:home_quote_index, index + 1)
    |> put_resp_header("cache-control", "private, no-store")
    |> render(:home, quote: Enum.at(@quotes, index))
  end
end
