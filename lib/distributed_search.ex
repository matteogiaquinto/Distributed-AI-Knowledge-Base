defmodule Knowledge.DistributedSearch do
  def search(query) do
    nodes = Knowledge.Ring.nodes()
    responses =
      nodes
      |> Task.async_stream(
        fn node ->
          :rpc.call(node, Knowledge.Store, :search, [query], 3_000)
        end,
        timeout: 5_000,
        on_timeout: :kill_task
      )
      |> Enum.zip(nodes)

    {documents, failures} =
      Enum.reduce(responses, {[], []}, fn
        {{:ok, results}, _node}, {documents, failures} when is_list(results) ->
          {results ++ documents, failures}

        {result, node}, {documents, failures} ->
          {documents, [{node, result} | failures]}
      end)

    %{
      documents: documents |> Enum.uniq() |> Enum.sort(),
      failures: Enum.reverse(failures)
    }
  end
end
