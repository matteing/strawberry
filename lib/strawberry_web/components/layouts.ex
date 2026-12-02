defmodule StrawberryWeb.Layouts do
  use StrawberryWeb, :html

  alias Strawberry.Apps

  embed_templates "layouts/*"

  attr :current_user, :any, required: true
  attr :flash, :map, required: true
  attr :active, :string, required: true
  slot :inner_block, required: true

  def app(assigns) do
    apps = Enum.filter(Apps.installed(), &(Apps.presets(assigns.current_user, &1) != []))
    assigns = assign(assigns, :apps, apps)

    ~H"""
    <div class="shell">
      <a href="#main" class="sr-only focus:not-sr-only">Skip to content</a>
      <header class="grid grid-cols-[1fr_auto] items-center header:min-h-[50px] header:grid-cols-[1fr_auto_1fr]">
        <.signature />
        <nav
          aria-label="Backoffice"
          class="col-span-2 row-start-2 flex flex-wrap justify-center gap-x-4 header:col-span-1 header:col-start-2 header:row-start-1"
        >
          <.nav_item href={~p"/admin"} icon="keys" current={@active == "keys"}>API keys</.nav_item>
          <.nav_item
            :for={app <- @apps}
            href={app_path(app.id)}
            icon={app.id}
            current={@active == app.id}
          >
            {app.name}
          </.nav_item>
        </nav>
        <.form
          for={to_form(%{})}
          id="sign-out"
          action={~p"/admin/logout"}
          class="col-start-2 row-start-1 justify-self-end header:col-start-3"
        >
          <button class="quiet">Sign out</button>
        </.form>
      </header>
      <main id="main" class="mx-auto max-w-reading space-y-4 pt-5 pb-12 header:pt-7">
        {render_slot(@inner_block)}
      </main>
    </div>
    """
  end

  def signature(assigns) do
    ~H"""
    <.link href={~p"/"} class="brand"><.icon name="ink-berry" class="size-6" />strawberry</.link>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, required: true
  attr :current, :boolean, required: true
  slot :inner_block, required: true

  defp nav_item(assigns) do
    ~H"""
    <.link href={@href} class="nav-link" aria-current={@current && "page"}>
      <.icon :if={@icon in ~w(keys mailbox music)} name={"ink-" <> @icon} class="size-[15px]" />
      {render_slot(@inner_block)}
    </.link>
    """
  end

  defp app_path("mailbox"), do: ~p"/admin/mailbox"
  defp app_path("music"), do: ~p"/admin/music/connection"
  defp app_path(id), do: ~p"/admin/apps/#{id}"
end
