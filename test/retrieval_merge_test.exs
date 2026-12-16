defmodule Knowledge.RetrievalMergeTest do
  use ExUnit.Case, async: true
  alias Knowledge.Retrieval

  test "a standalone process reports the unreachable ring instead of returning a complete result" do
    unless Node.alive?() do
      assert {:ok, %{sources: [], failures: errors}} = Retrieval.search_vector([1.0])
      assert Enum.sort(errors) == Enum.map(Knowledge.Ring.nodes(), &"#{&1}: disconnected")
    end
  end

  defp version(id, score, parent \\ nil) do
    %{
      id: id,
      hash: id,
      parent: parent,
      compatible: true,
      sources: [%{id: id <> ":0", score: score}]
    }
  end

  test "replicas do not take two places and equal scores have a stable order" do
    a = version("a", 0.8)
    b = version("b", 0.8)
    rows = [b, a, a, b, version("c", 0.5)]
    result = Retrieval.merge(rows, 2)
    assert Enum.map(result.sources, & &1.id) == ["a:0", "b:0"]
    assert result == Retrieval.merge(Enum.reverse(rows), 2)
  end

  test "only the visible leaves compete, including both branches of an update" do
    rows = [version("old", 1.0), version("left", 0.5, "old"), version("right", 0.9, "old")]
    assert Enum.map(Retrieval.merge(rows, 5).sources, & &1.id) == ["right:0", "left:0"]
  end

  test "divergent and incompatible copies are reported and excluded before ranking" do
    a = version("a", 1.0)
    b = %{version("b", 0.9) | compatible: false}
    rows = [a, %{a | hash: "other"}, b, b, version("c", 0.1)]

    assert %{conflicts: ["a"], incompatible: 1, sources: [%{id: "c:0"}]} =
             Retrieval.merge(rows, 1)
  end
end
