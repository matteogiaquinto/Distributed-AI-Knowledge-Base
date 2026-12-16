defmodule Knowledge.RingTest do
  use ExUnit.Case, async: true

  test "placement is deterministic and selects two different nodes" do
    for id <- Enum.map(1..500, &"document-#{&1}") do
      owners = Knowledge.Ring.owners(id)
      assert owners == Knowledge.Ring.owners(id)
      assert length(owners) == 2
      assert length(Enum.uniq(owners)) == 2
      assert Enum.all?(owners, &(&1 in Knowledge.Ring.nodes()))
    end
  end

  test "all three nodes participate for a sample of documents" do
    nodes = for id <- 1..500, node <- Knowledge.Ring.owners("document-#{id}"), into: MapSet.new(), do: node
    assert nodes == MapSet.new(Knowledge.Ring.nodes())
  end

  test "adding a node only changes the primary when that node takes ownership" do
    original = [:a, :b, :c]
    for id <- Enum.map(1..500, &"document-#{&1}") do
      [before] = Knowledge.Ring.owners(id, original, 1)
      [after_change] = Knowledge.Ring.owners(id, [:d | original], 1)
      assert before == after_change or after_change == :d
    end
  end
end
