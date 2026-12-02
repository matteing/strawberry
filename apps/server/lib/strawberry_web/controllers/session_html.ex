defmodule StrawberryWeb.SessionHTML do
  use StrawberryWeb, :html

  def new(assigns) do
    ~H"""
    <main class="shell max-w-sm pt-12 header:pt-24">
      <Layouts.signature href={~p"/"} />
      <div class="my-4">
        <.header>Sign in</.header>
      </div>
      <.panel aria-label="Sign in">
        <p :if={@error} class="notice" role="alert">{@error}</p>
        <.form
          :let={form}
          for={to_form(%{})}
          id="sign-in"
          action={~p"/admin/login"}
          class="stack py-4"
        >
          <.input
            id="username"
            field={form[:username]}
            label="Username"
            autocomplete="username"
            required
          />
          <.input
            id="password"
            field={form[:password]}
            type="password"
            label="Password"
            autocomplete="current-password"
            required
          />
          <.button>Sign in</.button>
        </.form>
      </.panel>
    </main>
    """
  end
end
