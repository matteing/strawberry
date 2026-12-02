defmodule StrawberryWeb.PageHTML do
  use StrawberryWeb, :html

  def home(assigns) do
    ~H"""
    <main class="shell flex min-h-svh items-center justify-center gap-3 py-8 sm:gap-5">
      <div role="img" aria-label="A winking strawberry">
        <.icon name="ink-berry" class="size-16 -rotate-6 text-berry sm:size-24" />
      </div>
      <figure class="speech-bubble max-w-md rounded-3xl border border-panel-edge bg-blush px-5 py-4 text-berry shadow-panel sm:px-7 sm:py-5">
        <blockquote cite={@quote.source} class="font-heading text-section leading-snug">
          {@quote.text}
        </blockquote>
      </figure>
    </main>
    """
  end
end
