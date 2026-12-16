defmodule Knowledge.FailureMonitor do
  @moduledoc "Detects membership changes and retries replica restoration."
  use GenServer
  require Logger

  @interval 5_000

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)
  def status, do: GenServer.call(__MODULE__, :status)

  @impl true
  def init(:ok) do
    if Node.alive?() do
      :net_kernel.monitor_nodes(true)
      send(self(), :check)
    end

    {:ok,
     %{
       task: nil,
       timer: nil,
       pending: false,
       status: %{state: "waiting", nodes: [], versions: nil}
     }}
  end

  @impl true
  def handle_call(:status, _from, state), do: {:reply, state.status, state}

  @impl true
  def handle_info({:timeout, ref, :check}, %{timer: ref} = state) do
    handle_info(:check, %{state | timer: nil})
  end

  # A membership event may have started a new pass while the timer expired.
  def handle_info({:timeout, _old, :check}, state), do: {:noreply, state}

  def handle_info(:check, %{task: nil} = state) do
    if state.timer, do: :erlang.cancel_timer(state.timer)

    task =
      Task.Supervisor.async_nolink(Knowledge.RepairSupervisor, fn ->
        alive =
          Enum.filter(Knowledge.Ring.nodes(), fn n -> n == node() or Node.ping(n) == :pong end)

        {alive, Knowledge.Repair.reconcile(alive)}
      end)

    {:noreply,
     %{
       state
       | task: task,
         timer: nil,
         pending: false,
         status: %{state: "checking", nodes: [], versions: nil}
     }}
  end

  def handle_info(:check, state), do: {:noreply, %{state | pending: true}}

  def handle_info({event, n}, state) when event in [:nodeup, :nodedown] do
    if n in Knowledge.Ring.nodes(), do: send(self(), :check)
    {:noreply, state}
  end

  def handle_info({ref, {alive, result}}, %{task: %{ref: ref}} = state) do
    Process.demonitor(ref, [:flush])

    {status, versions} =
      case result do
        {:ok, count} ->
          {"complete", count}

        {:error, :not_enough_nodes} ->
          Logger.warning("Replica repair waiting for at least two nodes")
          {"incomplete", nil}

        {:error, reason} ->
          Logger.warning("Replica repair incomplete: #{inspect(reason)}")
          {"incomplete", nil}
      end

    {:noreply,
     %{
       state
       | task: nil,
         timer: schedule(state.pending),
         pending: false,
         status: %{state: status, nodes: Enum.map(alive, &to_string/1), versions: versions}
     }}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %{task: %{ref: ref}} = state) do
    Logger.warning("Replica repair task failed: #{inspect(reason)}")

    {:noreply,
     %{
       state
       | task: nil,
         timer: schedule(state.pending),
         pending: false,
         status: %{state: "incomplete", nodes: [], versions: nil}
     }}
  end

  defp schedule(true) do
    send(self(), :check)
    nil
  end

  defp schedule(false), do: :erlang.start_timer(@interval, self(), :check)
end
