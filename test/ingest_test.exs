defmodule Knowledge.IngestTest do
  use ExUnit.Case, async: true

  test "splits long unicode text without losing characters" do
    text = String.duplicate("é", 2500)
    chunks = Knowledge.Ingest.chunks(text)
    assert Enum.all?(chunks, &(String.length(&1) <= 1200))
    assert Enum.join(chunks) == text
  end

  test "ignores empty paragraphs" do
    assert Knowledge.Ingest.chunks("  \n\n premier \n\n second \n") == ["premier", "second"]
  end
end
