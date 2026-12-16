defmodule Knowledge.Ring do
  @moduledoc """
  Deterministic consistent-hash placement on a fixed set of nodes.
  Membership changes and data migration are not handled yet.
  """

  @nodes [:"knowledge@node-a", :"knowledge@node-b", :"knowledge@node-c"]
  @virtual_nodes 32
  @replicas 2

  def nodes, do: @nodes

  def owners(id, nodes \\ @nodes, replicas \\ @replicas)
      when is_binary(id) and is_list(nodes) and is_integer(replicas) and replicas > 0 do
    ring =
      nodes
      |> Enum.uniq()
      |> Enum.flat_map(fn node ->
        for index <- 0..(@virtual_nodes - 1) do
          {hash("node:#{node}:#{index}"), node}
        end
      end)
      |> Enum.sort()

    position = hash("document:#{id}")
    {before, after_position} = Enum.split_while(ring, fn {point, _} -> point < position end)

    (after_position ++ before)
    |> Enum.map(fn {_point, node} -> node end)
    |> Enum.uniq()
    |> Enum.take(replicas)
  end

  defp hash(value), do: :crypto.hash(:sha256, value)
end
