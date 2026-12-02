defmodule Strawberry.RateLimit do
  @moduledoc "Per-node request limits for Strawberry's single-machine deployment."

  use GenServer

  @limits %{
    login: {8, 60},
    login_user: {8, 60},
    music_key_rotation: {5, 60},
    api_ip: {300, 60},
    api_key: {120, 60}
  }

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  def check(bucket, identity), do: GenServer.call(__MODULE__, {bucket, identity})

  @impl true
  def init(state) do
    Process.send_after(self(), :sweep, 60_000)
    {:ok, state}
  end

  @impl true
  def handle_call({bucket, identity}, _from, state) do
    {limit, seconds} = Map.fetch!(@limits, bucket)
    now = System.monotonic_time(:second)
    key = {bucket, identity}
    {count, expires} = Map.get(state, key, {0, now + seconds})

    cond do
      expires <= now ->
        {:reply, :ok, Map.put(state, key, {1, now + seconds})}

      count >= limit ->
        {:reply, {:limited, expires - now}, state}

      true ->
        {:reply, :ok, Map.put(state, key, {count + 1, expires})}
    end
  end

  @impl true
  def handle_info(:sweep, state) do
    now = System.monotonic_time(:second)
    Process.send_after(self(), :sweep, 60_000)
    {:noreply, Map.reject(state, fn {_, {_, expires}} -> expires <= now end)}
  end
end
