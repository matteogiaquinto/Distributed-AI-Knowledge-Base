defmodule Knowledge.FailoverRepairTest do
  use ExUnit.Case, async: true

  setup do
    {:ok, storage} =
      Agent.start_link(fn ->
        %{
          a: %{"ab" => "one", "ac" => "two"},
          b: %{"ab" => "one", "bc" => "three"},
          c: %{"ac" => "two", "bc" => "three"}
        }
      end)

    rpc = fn node, Knowledge.Store, operation, args, _timeout ->
      case {operation, args} do
        {:entries, []} ->
          Agent.get(storage, &Map.to_list(Map.fetch!(&1, node)))

        {:restore_if_missing, [id, payload]} ->
          Agent.get_and_update(storage, fn all ->
            entries = Map.fetch!(all, node)

            case Map.fetch(entries, id) do
              :error -> {:ok, put_in(all, [node, id], payload)}
              {:ok, ^payload} -> {:ok, all}
              {:ok, _} -> {{:error, :conflicting_copy}, all}
            end
          end)
      end
    end

    %{storage: storage, rpc: rpc}
  end

  test "both survivors gain every document and either survives a second loss", %{
    storage: storage,
    rpc: rpc
  } do
    assert {:ok, 3} = Knowledge.Repair.reconcile([:b, :c], rpc)
    assert Agent.get(storage, & &1.b) == %{"ab" => "one", "ac" => "two", "bc" => "three"}
    assert Agent.get(storage, & &1.c) == %{"ab" => "one", "ac" => "two", "bc" => "three"}
    assert {:error, :not_enough_nodes} = Knowledge.Repair.reconcile([:b], rpc)
    assert {:ok, 3} = Knowledge.Repair.reconcile([:b, :c], rpc)
  end

  test "conflicting copies are reported without overwriting either copy", %{
    storage: storage,
    rpc: rpc
  } do
    Agent.update(storage, &put_in(&1, [:c, "ab"], "other"))
    assert {:error, {:incomplete, errors}} = Knowledge.Repair.reconcile([:b, :c], rpc)
    assert {"ab", {:error, :conflicting_copies}} in errors
    assert Agent.get(storage, & &1.b["ab"]) == "one"
    assert Agent.get(storage, & &1.c["ab"]) == "other"
  end

  test "failed inventory stops the pass; a later pass retries", %{storage: storage, rpc: rpc} do
    failing = fn n, mod, op, args, timeout ->
      if n == :c and op == :entries,
        do: {:badrpc, :timeout},
        else: rpc.(n, mod, op, args, timeout)
    end

    assert {:error, {:inventory_failed, _}} = Knowledge.Repair.reconcile([:b, :c], failing)
    refute Map.has_key?(Agent.get(storage, & &1.b), "ac")
    assert {:ok, 3} = Knowledge.Repair.reconcile([:b, :c], rpc)
  end

  test "a failed write is retried without losing a surviving copy", %{storage: storage, rpc: rpc} do
    failing = fn n, mod, op, args, timeout ->
      if n == :c and op == :restore_if_missing,
        do: {:badrpc, :timeout},
        else: rpc.(n, mod, op, args, timeout)
    end

    assert {:error, {:incomplete, _}} = Knowledge.Repair.reconcile([:b, :c], failing)
    assert Agent.get(storage, & &1.b["ab"]) == "one"
    assert {:ok, 3} = Knowledge.Repair.reconcile([:b, :c], rpc)
    assert Agent.get(storage, & &1.c["ab"]) == "one"
  end

  test "the original owners regain a missing version when all nodes return" do
    [a, b, c] = nodes = Knowledge.Ring.nodes()
    id = "version:returning-node"
    [owner | _] = Knowledge.Ring.owners(id)
    other = Enum.find(nodes, &(&1 != owner))
    {:ok, storage} = Agent.start_link(fn -> %{a => %{}, b => %{}, c => %{}} end)
    Agent.update(storage, &put_in(&1, [other, id], "payload"))

    rpc = fn n, Knowledge.Store, operation, args, _timeout ->
      case {operation, args} do
        {:entries, []} ->
          Agent.get(storage, &Map.to_list(Map.fetch!(&1, n)))

        {:restore_if_missing, [key, value]} ->
          Agent.update(storage, &put_in(&1, [n, key], value))
          :ok
      end
    end

    assert {:ok, 1} = Knowledge.Repair.reconcile(nodes, rpc)

    for n <- Knowledge.Ring.owners(id) do
      assert Agent.get(storage, &get_in(&1, [n, id])) == "payload"
    end

    assert Agent.get(storage, &get_in(&1, [other, id])) == "payload"
  end
end
