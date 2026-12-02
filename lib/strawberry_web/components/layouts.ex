defmodule StrawberryWeb.Layouts do
  use StrawberryWeb, :html

  alias Strawberry.Apps

  embed_templates "layouts/*"

  attr :current_user, :any, required: true
  attr :flash, :map, required: true
  attr :active, :string, required: true
  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :apps, Apps.with_presets(assigns.current_user))

    ~H"""
    <div class="shell">
      <a href="#main" class="sr-only focus:not-sr-only">Skip to content</a>
      <header class="grid grid-cols-[1fr_auto] items-center header:min-h-[50px] header:grid-cols-[1fr_auto_1fr]">
        <.signature href={~p"/admin"} />
        <nav
          aria-label="Backoffice"
          class="col-span-2 row-start-2 flex flex-wrap justify-center gap-x-4 header:col-span-1 header:col-start-2 header:row-start-1"
        >
          <.nav_item href={~p"/admin"} icon="ink-keys" current={@active == "keys"}>
            API keys
          </.nav_item>
          <.nav_item
            :for={{app, _presets} <- @apps}
            href={Apps.backoffice_path(app)}
            icon={Map.get(app, :icon)}
            current={@active == app.id}
          >
            {app.name}
          </.nav_item>
          <.nav_item
            :if={@current_user.role == :superuser}
            href={~p"/admin/tasks"}
            icon="ink-tasks"
            current={false}
          >
            Tasks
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
        <.flash_group flash={@flash} />
        {render_slot(@inner_block)}
      </main>
    </div>
    """
  end

  attr :flash, :map, required: true

  defp flash_group(assigns) do
    assigns =
      assign(assigns,
        info: Phoenix.Flash.get(assigns.flash, :info),
        error: Phoenix.Flash.get(assigns.flash, :error)
      )

    ~H"""
    <div
      id="flash-info"
      role="status"
      class={if(@info, do: "rounded-control bg-leaf-light px-4 py-3 text-leaf", else: "sr-only")}
    >
      {@info}
    </div>
    <div id="flash-error" role="alert" class={if(@error, do: "notice", else: "sr-only")}>
      {@error}
    </div>
    """
  end

  attr :href, :string, required: true

  def signature(assigns) do
    ~H"""
    <.link href={@href} class="brand"><.icon name="ink-berry" class="size-6" />strawberry</.link>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, default: nil
  attr :current, :boolean, required: true
  slot :inner_block, required: true

  defp nav_item(assigns) do
    ~H"""
    <.link href={@href} class="nav-link" aria-current={@current && "page"}>
      <.icon :if={@icon} name={@icon} class="size-[15px]" />
      {render_slot(@inner_block)}
    </.link>
    """
  end
end
