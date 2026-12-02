defmodule StrawberryWeb.ErrorJSONTest do
  use StrawberryWeb.ConnCase, async: true

  test "renders 404" do
    assert StrawberryWeb.ErrorJSON.render("404.json", %{}) == %{
             code: "not_found",
             message: "Not Found",
             request_id: nil
           }
  end

  test "renders 500" do
    assert StrawberryWeb.ErrorJSON.render("500.json", %{}) ==
             %{code: "internal_error", message: "Internal Server Error", request_id: nil}
  end
end
