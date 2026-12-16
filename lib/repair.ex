defmodule Knowledge.Repair do
  @moduledoc """
  On-demand repair for immutable documents in the fixed ring.
  Divergent copies are reported, never overwritten.
  """
  @timeout 3_000

  @doc """
  Restore a second copy on the currently reachable nodes and restore the
  original owners when they return. Never delete copies or overwrite conflicts.
  A failed inventory aborts the whole pass and can be retried later.
  """
  def reconcile(nodes, rpc \\ &:rpc.call/5) do
    nodes = Enum.uniq(nodes)

    if length(nodes) < 2 do
      {:error, :not_enough_nodes}
    else
      inventories = Enum.map(nodes, fn n -> {n, rpc.(n, Knowledge.Store, :entries, [], @timeout)} end)

      if Enum.all?(inventories, fn {_n, entries} -> is_list(entries) end) do
        groups = inventories |> Enum.flat_map(fn {n, entries} ->
          Enum.map(entries, fn {id, payload} -> {id, n, payload} end)
        end) |> Enum.group_by(&elem(&1, 0))

        results = Enum.map(groups, fn {id, copies} ->
          payloads = copies |> Enum.map(&elem(&1, 2)) |> Enum.uniq()
          case payloads do
            [payload] ->
              # With two survivors both must hold every visible version. With
              # all members back, restore the original deterministic owners.
              targets = if length(nodes) == 2, do: nodes, else: Knowledge.Ring.owners(id)
              existing = Enum.map(copies, &elem(&1, 1))
              writes = targets |> Enum.reject(&(&1 in existing)) |> Enum.map(fn n ->
                {n, rpc.(n, Knowledge.Store, :restore_if_missing, [id, payload], @timeout)}
              end)
              {id, if(Enum.all?(writes, fn {_n, result} -> result == :ok end), do: :ok, else: {:error, writes})}
            _ -> {id, {:error, :conflicting_copies}}
          end
        end)

        errors = Enum.reject(results, fn {_id, result} -> result == :ok end)
        if errors == [], do: {:ok, length(results)}, else: {:error, {:incomplete, errors}}
      else
        {:error, {:inventory_failed, inventories |> Enum.reject(fn {_n, entries} -> is_list(entries) end)}}
      end
    end
  end

  # Triggered by a user request, never on a periodic timer.
  def repair_later(ids) do
    ids |> Enum.uniq() |> Enum.each(fn id ->
      Task.Supervisor.start_child(Knowledge.RepairSupervisor, fn -> repair(id) end)
    end)
    :ok
  end

  def repair(id) when is_binary(id) do
    owners = Knowledge.Ring.owners(id)
    reads = Enum.map(owners, fn node ->
      {node, :rpc.call(node, Knowledge.Store, :get, [id], @timeout)}
    end)

    values = reads |> Enum.flat_map(fn
      {_node, {:ok, text}} -> [text]
      _ -> []
    end) |> Enum.uniq()

    case values do
      [] -> {:error, {:no_available_copy, reads}}
      [_first, _second | _] -> {:error, {:conflicting_copies, reads}}
      [text] -> restore_missing(reads, id, text)
    end
  end

  defp restore_missing(reads, id, text) do
    results = Enum.map(reads, fn
      {node, :error} ->
        {node, :rpc.call(node, Knowledge.Store, :restore_if_missing, [id, text], @timeout)}
      {node, {:ok, ^text}} -> {node, :ok}
      {node, error} -> {node, error}
    end)

    if Enum.all?(results, fn {_node, result} -> result == :ok end) do
      {:ok, results}
    else
      {:error, {:incomplete, results}}
    end
  end
end
