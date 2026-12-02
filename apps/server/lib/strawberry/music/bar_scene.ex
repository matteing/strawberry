defmodule Strawberry.Music.BarScene do
  @moduledoc "Caches the most recent BUSY Bar artwork scene and bounds concurrent rendering."
  use GenServer

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def fetch(url), do: GenServer.call(__MODULE__, {:fetch, url}, 15_000)

  @impl true
  def init(_), do: {:ok, %{cache: nil, job: nil}}

  @impl true
  def handle_call({:fetch, url}, _from, %{cache: {url, data}} = state),
    do: {:reply, {:ok, data}, state}

  def handle_call({:fetch, url}, from, %{job: nil} = state) do
    task = Task.Supervisor.async_nolink(Strawberry.Music.RenderTasks, fn -> render(url) end)
    {:noreply, %{state | job: {task.ref, from, url}}}
  end

  def handle_call({:fetch, _}, _, state), do: {:reply, :unavailable, state}

  @impl true
  def handle_info({ref, result}, %{job: {ref, from, url}} = state) do
    Process.demonitor(ref, [:flush])
    GenServer.reply(from, result)

    case result do
      {:ok, data} -> {:noreply, %{state | job: nil, cache: {url, data}}}
      _ -> {:noreply, %{state | job: nil}}
    end
  end

  def handle_info({:DOWN, ref, _, _, _}, %{job: {ref, from, _}} = state) do
    GenServer.reply(from, :unavailable)
    {:noreply, %{state | job: nil}}
  end

  defp render(url) do
    with exe when is_binary(exe) <- System.find_executable("jam-render"),
         {data, 0} <- System.cmd(exe, [url]) do
      {:ok, data}
    else
      _ -> :unavailable
    end
  end
end
