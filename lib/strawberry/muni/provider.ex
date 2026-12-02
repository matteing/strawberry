defmodule Strawberry.Muni.Provider do
  @base "https://webservices.umoiq.com/api/pub/v1/agencies/sfmta-cis"
  def fetch(code) do
    key = Application.get_env(:strawberry, :muni_api_key)

    with true <- is_binary(key) and key != "",
         {:ok, response} <-
           Req.get(@base <> "/stopcodes/" <> code <> "/predictions",
             params: [key: key],
             retry: false,
             redirect: false,
             receive_timeout: 5000
           ) do
      case response do
        %{status: 200, body: groups} when is_list(groups) -> normalize(groups)
        %{status: 429} -> {:error, :throttled}
        _ -> {:error, :unavailable}
      end
    else
      _ -> {:error, :unavailable}
    end
  end

  def normalize(groups) do
    if Enum.all?(groups, &match?(%{"route" => %{"id" => _}, "values" => v} when is_list(v), &1)) do
      {:ok,
       for(
         %{"route" => %{"id" => route}, "values" => values} <- groups,
         %{"timestamp" => ts, "direction" => %{"destinationName" => dir} = direction} = v <-
           values,
         is_binary(dir) and is_integer(ts),
         {:ok, time} <- [DateTime.from_unix(ts, :millisecond)],
         do:
           {route, String.downcase(direction["name"] || dir), time, v["tripId"], v["isDeparture"]}
       )}
    else
      {:error, :unavailable}
    end
  end
end
