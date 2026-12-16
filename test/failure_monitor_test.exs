defmodule Knowledge.FailureMonitorTest do
  use ExUnit.Case, async: true
  alias Knowledge.FailureMonitor

  test "a membership change replaces the periodic timer, including a late timeout message" do
    timer = :erlang.start_timer(60_000, self(), :check)
    initial = %{task: nil, timer: timer, pending: false, status: %{}}
    {:noreply, busy} = FailureMonitor.handle_info(:check, initial)
    ref = busy.task.ref
    assert :erlang.read_timer(timer) == false
    assert {:noreply, ^busy} = FailureMonitor.handle_info({:timeout, timer, :check}, busy)
    assert_receive {^ref, _} = done, 5_000
    {:noreply, idle} = FailureMonitor.handle_info(done, busy)
    assert is_reference(idle.timer)
    assert {:noreply, ^idle} = FailureMonitor.handle_info({:timeout, timer, :check}, idle)
    :erlang.cancel_timer(idle.timer)
  end

  test "several checks requested during a pass result in just one immediate retry" do
    ref = make_ref()
    busy = %{task: %{ref: ref}, timer: nil, pending: false, status: %{}}
    {:noreply, state} = FailureMonitor.handle_info(:check, busy)
    {:noreply, state} = FailureMonitor.handle_info(:check, state)
    assert state.pending

    assert {:noreply, %{task: nil, pending: false, timer: nil}} =
             FailureMonitor.handle_info({ref, {[], {:ok, 0}}}, state)

    assert_received :check
    refute_received :check
  end
end
