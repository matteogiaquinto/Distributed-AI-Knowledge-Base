defmodule Knowledge.Retrieval do
  @moduledoc "Recherche vectorielle distribuée pour un petit corpus."

  def search(question, limit \\ 5) do
    with {:ok, [query]} <- Knowledge.Ollama.embed([question]) do
      search_vector(query, limit)
    end
  end

  @doc """
  Recherche un vecteur déjà calculé. Le mode séquentiel sert de témoin pour
  mesurer la concurrence sans modifier le classement ni appeler Ollama.
  """
  def search_vector(query, limit \\ 5, mode \\ :concurrent)
      when is_list(query) and is_integer(limit) and limit > 0 and
             mode in [:sequential, :concurrent] do
    # The monitor reconnects peers. A query should not have to resolve the
    # host name of a stopped container again for every incoming question.
    connected = [node() | Node.list()]
    {nodes, missing} = Enum.split_with(Knowledge.Ring.nodes(), &(&1 in connected))
    unavailable = Enum.map(missing, &"#{&1}: disconnected")
    concurrency = if mode == :sequential, do: 1, else: max(length(nodes), 1)

    replies =
      Task.async_stream(
        nodes,
        fn n -> {n, :rpc.call(n, __MODULE__, :local, [query], 5_000)} end,
        max_concurrency: concurrency,
        timeout: 6_000,
        on_timeout: :kill_task
      )

    {versions, failures} =
      Enum.reduce(replies, {[], unavailable}, fn
        {:ok, {_, result}}, {data, failures} when is_list(result) -> {result ++ data, failures}
        other, {data, failures} -> {data, [inspect(other) | failures]}
      end)

    {:ok, Map.put(merge(versions, limit), :failures, failures)}
  end

  @doc "Fusionne les versions visibles avant de limiter le nombre de passages."
  def merge(versions, limit) do
    {valid, conflicts} =
      versions
      |> Enum.group_by(& &1.id)
      |> Enum.reduce({[], []}, fn {id, [first | rest]}, {valid, conflicts} ->
        if Enum.all?(rest, &(&1.hash == first.hash)) do
          {[first | valid], conflicts}
        else
          {valid, [id | conflicts]}
        end
      end)

    parents = MapSet.new(valid, & &1.parent)

    sources =
      valid
      |> Enum.reject(&(MapSet.member?(parents, &1.id) or not &1.compatible))
      |> Enum.flat_map(& &1.sources)
      |> Enum.sort_by(&{-&1.score, &1.id})
      |> Enum.take(limit)

    %{
      sources: sources,
      conflicts: Enum.sort(conflicts),
      incompatible: Enum.count(valid, &(not &1.compatible))
    }
  end

  # Each node scores its own passages and sends scores/excerpts, not vectors.
  def local(query) do
    model = System.get_env("OLLAMA_EMBED_MODEL", "qwen3-embedding:0.6b")

    Knowledge.Store.entries()
    |> Enum.flat_map(fn {id, payload} ->
      case Knowledge.Documents.decode(id, payload) do
        {:ok, %{chunks: chunks, name: name} = v} when is_list(chunks) and is_binary(name) ->
          sources =
            chunks
            |> Enum.with_index()
            |> Enum.flat_map(fn
              {%{text: text, vector: vector}, index} when is_binary(text) and is_list(vector) ->
                case cosine(query, vector) do
                  score when is_float(score) and score > 0.0 ->
                    [%{id: "#{id}:#{index}", title: name, excerpt: text, score: score}]

                  _ ->
                    []
                end

              _ ->
                []
            end)

          [
            %{
              id: id,
              parent: v.parent,
              hash: :crypto.hash(:sha256, payload),
              compatible: Map.get(v, :embedding_model) == model,
              sources: sources
            }
          ]

        _ ->
          []
      end
    end)
  end

  defp cosine(a, b) when length(a) == length(b) and a != [] do
    if Enum.all?(b, &is_number/1) do
      dot = Enum.zip(a, b) |> Enum.reduce(0.0, fn {x, y}, sum -> sum + x * y end)
      aa = Enum.reduce(a, 0.0, fn x, sum -> sum + x * x end)
      bb = Enum.reduce(b, 0.0, fn x, sum -> sum + x * x end)
      if aa > 0 and bb > 0, do: dot / :math.sqrt(aa * bb), else: nil
    end
  end

  defp cosine(_, _), do: nil
end
