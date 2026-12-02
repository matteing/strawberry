defmodule StrawberryWeb.BackofficeComponentsTest do
  use StrawberryWeb.ConnCase

  import Phoenix.Component
  import Phoenix.LiveViewTest
  import StrawberryWeb.CoreComponents, only: [input: 1]

  alias Strawberry.Accounts

  test "visible inputs keep labels, caller descriptions, and linked error messages" do
    for {type, selector} <- [
          {"text", "input[type=text]"},
          {"checkbox", "input[type=checkbox]"},
          {"select", "select"},
          {"textarea", "textarea"}
        ] do
      assigns = %{type: type, errors: ["First error", "Second error"]}
      document = render_component(&example_input/1, assigns) |> LazyHTML.from_fragment()

      control = LazyHTML.query(document, "label[for=settings] #{selector}#settings")

      assert LazyHTML.attribute(control, "aria-describedby") == ["help settings-errors"]
      assert LazyHTML.attribute(control, "aria-invalid") == ["true"]
      assert LazyHTML.attribute(control, "tabindex") == []

      assert LazyHTML.query(document, "#settings-errors p")
             |> Enum.map(&String.trim(LazyHTML.text(&1))) ==
               assigns.errors
    end

    document =
      render_component(&example_input/1, type: "text", errors: [])
      |> LazyHTML.from_fragment()

    control = LazyHTML.query(document, "input#settings")
    assert LazyHTML.attribute(control, "aria-describedby") == ["help"]
    assert LazyHTML.attribute(control, "aria-invalid") == []
    assert Enum.empty?(LazyHTML.query(document, "#settings-errors"))
  end

  test "form field errors use the generated field ID and respect unused input metadata" do
    for params <- [%{"email" => ""}, %{"email" => "", "_unused_email" => ""}] do
      form = to_form(params, as: :profile, errors: [email: {"is required", []}])
      document = render_component(&field_input/1, form: form) |> LazyHTML.from_fragment()
      control = LazyHTML.query(document, "label[for=profile_email] input#profile_email")

      if Map.has_key?(params, "_unused_email") do
        assert LazyHTML.attribute(control, "aria-invalid") == []
        assert Enum.empty?(LazyHTML.query(document, "#profile_email-errors"))
      else
        assert LazyHTML.attribute(control, "aria-describedby") == ["profile_email-errors"]
        assert LazyHTML.attribute(control, "aria-invalid") == ["true"]

        assert document |> LazyHTML.query("#profile_email-errors") |> LazyHTML.text() =~
                 "is required"
      end
    end
  end

  test "the connected backoffice view renders and updates the shared flash regions", %{conn: conn} do
    {:ok, user} = Accounts.bootstrap_user(:regular, "flash-viewer", "local-test-password")

    conn =
      Plug.Test.init_test_session(conn, %{
        "session_token" => Accounts.create_session(user),
        "phoenix_flash" => %{"info" => "Saved", "error" => "Try again"}
      })

    assert {:ok, view, html} = live(conn, ~p"/admin/apps/mailbox")
    assert has_element?(view, "#flash-info[role=status]", "Saved")
    assert has_element?(view, "#flash-error[role=alert]", "Try again")
    assert html |> LazyHTML.from_fragment() |> LazyHTML.query("#flash-info") |> Enum.count() == 1

    render_click(view, "lv:clear-flash", %{"key" => "info"})

    assert has_element?(view, "#flash-info.sr-only[role=status]")
    refute has_element?(view, "#flash-info", "Saved")
    assert has_element?(view, "#flash-error[role=alert]", "Try again")
  end

  defp example_input(assigns) do
    ~H"""
    <p id="help">Help text</p>
    <.input
      name="settings"
      type={@type}
      label="Settings"
      options={[{"Example", "example"}]}
      value={nil}
      errors={@errors}
      aria-describedby="help"
    />
    """
  end

  defp field_input(assigns) do
    ~H"""
    <.input field={@form[:email]} label="Email" type="email" />
    """
  end
end
