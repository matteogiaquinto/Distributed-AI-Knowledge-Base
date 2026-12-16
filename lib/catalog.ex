defmodule Knowledge.Catalog do
  @moduledoc "Liste les documents indexés accessibles sur les nœuds."

  def list do
    replies = Knowledge.Ring.nodes() |> Task.async_stream(fn n ->
      {n, :rpc.call(n, Knowledge.Store, :entries, [], 5_000)}
    end, timeout: 6_000, on_timeout: :kill_task) |> Enum.to_list()
    {entries, failures} = Enum.reduce(replies, {[], []}, fn
      {:ok, {_, entries}}, {all, failed} when is_list(entries) -> {entries ++ all, failed}
      other, {all, failed} -> {all, [inspect(other) | failed]}
    end)
    groups = Enum.group_by(entries, &elem(&1, 0), &elem(&1, 1))
    versions = groups |> Enum.flat_map(fn {id, copies} ->
      case Enum.uniq(copies) do
        [payload] -> case Knowledge.Documents.decode(id, payload) do
          {:ok, %{name: name, chunks: _} = version} when is_binary(name) -> [version]
          _ -> []
        end
        _ -> []
      end
    end)
    parents = versions |> Enum.map(& &1.parent) |> MapSet.new()
    documents = versions |> Enum.reject(&MapSet.member?(parents, &1.version_id))
      |> Enum.map(&%{id: &1.version_id, name: &1.name}) |> Enum.sort_by(& &1.name)
    conflicts = Enum.count(groups, fn {_id, copies} -> length(Enum.uniq(copies)) > 1 end)
    %{documents: documents, incomplete: failures != [] or conflicts > 0}
  end
end
