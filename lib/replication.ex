defmodule Knowledge.Replication do
  @moduledoc """
  Create immutable documents on their owners. An error may mean only some
  copies were written; retries with the same content are safe.
  """
  def put(id, text) do
    results =
      Enum.map(Knowledge.Ring.owners(id), fn node ->
        result = :rpc.call(node, Knowledge.Store, :restore_if_missing, [id, text], 3_000)
        {node, result}
      end)

    if Enum.all?(results, fn {_node, result} -> result == :ok end) do
      {:ok, results}
    else
      {:error, results}
    end
  end
end
