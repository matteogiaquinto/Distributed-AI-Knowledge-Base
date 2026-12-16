defmodule Knowledge.RetrievalTest do
  use ExUnit.Case, async: false

  test "local scoring returns text and not stored vectors" do
    id = "version:test-#{System.system_time(:nanosecond)}"
    version = %{version_id: id, document_id: "document:test", parent: nil, origin: node(),
      name: "essai.txt", text: "Un passage", embedding_model: System.get_env("OLLAMA_EMBED_MODEL", "qwen3-embedding:0.6b"),
      chunks: [%{text: "Un passage", vector: [1.0, 0.0]}]}
    payload = version |> :erlang.term_to_binary() |> Base.encode64()
    assert :ok = Knowledge.Store.restore_if_missing(id, payload)
    result = Knowledge.Retrieval.local([1.0, 0.0]) |> Enum.find(&(&1.id == id))
    assert result.compatible
    assert [%{excerpt: "Un passage", score: 1.0}] = result.sources
    refute Map.has_key?(hd(result.sources), :vector)
  end
end
