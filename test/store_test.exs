defmodule Knowledge.StoreTest do
  use ExUnit.Case, async: false

  test "a restored copy is idempotent and does not overwrite different content" do
    id = "test-#{System.system_time(:nanosecond)}"
    assert :ok = Knowledge.Store.restore_if_missing(id, "premiere version")
    assert :ok = Knowledge.Store.restore_if_missing(id, "premiere version")
    assert {:error, :conflicting_copy} = Knowledge.Store.restore_if_missing(id, "autre texte")
    assert {:ok, "premiere version"} = Knowledge.Store.get(id)
  end

  test "concurrent conflicting writes cannot silently replace a local copy" do
    id = "race-#{System.system_time(:nanosecond)}"
    results = ["premier", "second"] |> Task.async_stream(fn text ->
      {text, Knowledge.Store.restore_if_missing(id, text)}
    end) |> Enum.map(fn {:ok, result} -> result end)
    assert Enum.count(results, fn {_, result} -> result == :ok end) == 1
    assert Enum.count(results, fn {_, result} -> result == {:error, :conflicting_copy} end) == 1
    {winner, :ok} = Enum.find(results, fn {_, result} -> result == :ok end)
    assert {:ok, ^winner} = Knowledge.Store.get(id)
  end
end
