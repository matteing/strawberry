defmodule StrawberryWeb.PageHTML do
  use StrawberryWeb, :html

  def home(assigns) do
    ~H"""
    <main class="home">
      <div role="img" aria-label="A winking strawberry">
        <img src={~p"/images/favicon.svg"} width="80" height="80" alt="" />
      </div>
      <figure>
        <blockquote cite={@quote.source}>
          {@quote.text}
        </blockquote>
      </figure>
    </main>
    """
  end
end
