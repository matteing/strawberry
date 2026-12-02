defmodule StrawberryWeb.CoreComponents do
  @moduledoc "Shared controls, typography and surfaces for Strawberry’s backoffice."
  use Phoenix.Component

  @doc """
  Renders a button with navigation support.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" variant="primary">Send!</.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled type)
  attr :class, :any
  attr :variant, :string, default: "primary", values: ~w(primary secondary)
  slot :inner_block, required: true

  def button(%{rest: rest} = assigns) do
    assigns =
      assign(assigns, :class, [
        "control",
        if(assigns.variant == "primary", do: "control-primary", else: "control-secondary"),
        assigns[:class]
      ])

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@class} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@class} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as radio, are best
  written directly in your templates.

  ## Examples

  ```heex
  <.input field={@form[:email]} type="email" />
  <.input name="my-input" value={nil} errors={["Enter a value"]} />
  ```

  ## Select type

  When using `type="select"`, you must pass the `options` and optionally
  a `value` to mark which option should be preselected.

  ```heex
  <.input field={@form[:user_type]} type="select" options={["Admin": "admin", "User": "user"]} />
  ```

  For more information on what kind of data can be passed to `options` see
  [`options_for_select`](https://phoenix-html.hexdocs.pm/Phoenix.HTML.Form.html#options_for_select/2).
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week hidden)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :any, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :any, default: nil, doc: "the input error class to use over defaults"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors =
      if Phoenix.Component.used_input?(field),
        do: Enum.map(field.errors, &translate_error/1),
        else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, errors ++ assigns.errors)
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "hidden"} = assigns) do
    ~H"""
    <input type="hidden" id={@id} name={@name} value={@value} {@rest} />
    """
  end

  def input(assigns) do
    id = assigns.id || assigns.name
    error_id = "#{id}-errors"

    rest =
      if assigns.errors == [] do
        assigns.rest
      else
        assigns.rest
        |> Map.update(:"aria-describedby", error_id, fn description ->
          Enum.join(Enum.reject([description, error_id], &(&1 in [nil, ""])), " ")
        end)
        |> Map.put(:"aria-invalid", "true")
      end

    assigns
    |> assign(id: id, error_id: error_id, rest: rest)
    |> visible_input()
  end

  defp visible_input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="min-w-0">
      <label for={@id}>
        <input
          type="hidden"
          name={@name}
          value="false"
          disabled={@rest[:disabled]}
          form={@rest[:form]}
        />
        <span class="inline-flex min-h-11 items-center gap-2">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "size-4 accent-jam"}
            {@rest}
          />
          {@label}
        </span>
      </label>
      <.field_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp visible_input(%{type: "select"} = assigns) do
    ~H"""
    <div class="min-w-0">
      <label for={@id}>
        <span :if={@label} class="field-label">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || "field", @errors != [] && (@error_class || "border-jam")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.field_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp visible_input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="min-w-0">
      <label for={@id}>
        <span :if={@label} class="field-label">{@label}</span>
        <textarea
          id={@id}
          name={@name}
          class={[
            @class || "field",
            @errors != [] && (@error_class || "border-jam")
          ]}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.field_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp visible_input(assigns) do
    ~H"""
    <div class="min-w-0">
      <label for={@id}>
        <span :if={@label} class="field-label">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[
            @class || "field",
            @errors != [] && (@error_class || "border-jam")
          ]}
          {@rest}
        />
      </label>
      <.field_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  attr :id, :string, required: true
  attr :errors, :list, required: true

  defp field_errors(assigns) do
    ~H"""
    <div :if={@errors != []} id={@id}>
      <p :for={message <- @errors} class="mt-1.5 flex items-center gap-2 text-caption text-jam">
        {message}
      </p>
    </div>
    """
  end

  @doc """
  Renders a header with title.
  """
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <header class="page-head">
      <div>
        <h1>{render_slot(@inner_block)}</h1>
        <p :if={@subtitle != []} class="meta">{render_slot(@subtitle)}</p>
      </div>
      <div :if={@actions != []}>{render_slot(@actions)}</div>
    </header>
    """
  end

  attr :title, :string, default: nil
  attr :rest, :global
  slot :actions
  slot :inner_block, required: true

  def panel(assigns) do
    ~H"""
    <section class="panel" {@rest}>
      <div :if={@title} class="panel-head">
        <h2>{@title}</h2>
        {render_slot(@actions)}
      </div>
      {render_slot(@inner_block)}
    </section>
    """
  end

  @doc """
  Renders a decorative symbol from Strawberry’s SVG sprite.

  Pass a name such as `ink-berry` and use `class` to set its size or color.
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"

  def icon(%{name: "ink-" <> id} = assigns) do
    assigns = assign(assigns, :id, id)

    ~H"""
    <svg class={@class} aria-hidden="true" focusable="false">
      <use href={"/images/strawberry-icons.svg#" <> @id} />
    </svg>
    """
  end

  defp translate_error({msg, opts}) do
    Enum.reduce(opts, msg, fn {key, value}, acc ->
      String.replace(acc, "%{#{key}}", fn _ -> to_string(value) end)
    end)
  end
end
