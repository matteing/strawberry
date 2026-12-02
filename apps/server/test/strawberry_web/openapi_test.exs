defmodule StrawberryWeb.OpenApiTest do
  use ExUnit.Case, async: true

  test "every public route documents the bearer and method error contracts" do
    spec = File.read!("../../openapi.json") |> Jason.decode!()

    documented =
      for {path, item} <- spec["paths"],
          String.starts_with?(path, "/v1/"),
          {method, op} <- item,
          method != "parameters",
          into: MapSet.new() do
        for status <- ~w(401 405 429 503) do
          assert op["responses"][status] == %{"$ref" => "#/components/responses/Http#{status}"}
          assert spec["components"]["responses"]["Http#{status}"]
        end

        {method, path}
      end

    routed =
      for route <- Phoenix.Router.routes(StrawberryWeb.Router),
          String.starts_with?(route.path, "/v1/"),
          route.verb != :*,
          into: MapSet.new() do
        {Atom.to_string(route.verb), Regex.replace(~r/:([a-z_]+)/, route.path, "{\\1}")}
      end

    assert routed == documented
  end
end
