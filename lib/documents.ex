defmodule Knowledge.Documents do
  @moduledoc """
  Immutable document versions. A new version points to its parent; concurrent
  versions may form branches and there is deliberately no automatic 'latest'.
  """
  @prefix "version:"

  def create(text) when is_binary(text) do
    publish(%{document_id: new_id("document:"), version_id: new_id(@prefix),
      parent: nil, origin: node(), text: text})
  end

  def create_indexed(name, text, chunks) when is_binary(name) and is_binary(text) and is_list(chunks) do
    publish(%{document_id: new_id("document:"), version_id: new_id(@prefix),
      parent: nil, origin: node(), name: name, text: text, chunks: chunks,
      embedding_model: System.get_env("OLLAMA_EMBED_MODEL", "qwen3-embedding:0.6b")})
  end

  def new_version(parent_id, text) when is_binary(parent_id) and is_binary(text) do
    with {:ok, parent} <- get(parent_id),
         true <- parent.origin == node() do
      case parent do
        %{name: name, chunks: _} ->
          chunks = Knowledge.Ingest.chunks(text)
          if chunks == [] do
            {:error, :empty_document}
          else
            with {:ok, vectors} <- Knowledge.Ollama.embed(chunks) do
              indexed = Enum.zip(chunks, vectors) |> Enum.map(fn {part, vector} -> %{text: part, vector: vector} end)
              publish(%{document_id: parent.document_id, version_id: new_id(@prefix),
                parent: parent.version_id, origin: parent.origin, name: name, text: text,
                chunks: indexed, embedding_model: System.get_env("OLLAMA_EMBED_MODEL", "qwen3-embedding:0.6b")})
            end
          end
        _ -> publish(%{document_id: parent.document_id, version_id: new_id(@prefix),
          parent: parent.version_id, origin: parent.origin, text: text})
      end
    else
      false -> {:error, :not_origin_node}
      error -> error
    end
  end

  def get(version_id) when is_binary(version_id) do
    # Failover copies may live on a node outside the original pair.
    reads = Enum.map(Knowledge.Ring.nodes(), fn owner ->
      {owner, :rpc.call(owner, Knowledge.Store, :get, [version_id], 3_000)}
    end)

    payloads = reads |> Enum.flat_map(fn
      {_owner, {:ok, payload}} -> [payload]
      _ -> []
    end) |> Enum.uniq()

    case payloads do
      [] -> {:error, {:no_available_copy, reads}}
      [payload] -> decode(version_id, payload)
      _ -> {:error, {:conflicting_copies, reads}}
    end
  end

  # Called by search to expose document text, never encoded metadata.
  def search_text(id, payload) do
    if String.starts_with?(id, @prefix) do
      case decode(id, payload) do
        {:ok, version} -> {:ok, version.text}
        _ -> :error
      end
    else
      {:ok, payload}
    end
  end

  defp publish(version) do
    payload = version |> :erlang.term_to_binary() |> Base.encode64()
    case Knowledge.Replication.put(version.version_id, payload) do
      {:ok, results} -> {:ok, version, results}
      {:error, results} -> {:error, {:incomplete, version.version_id, results}}
    end
  end

  def decode(id, payload) do
    with {:ok, binary} <- Base.decode64(payload),
         {:ok, version} <- safe_term(binary),
         %{document_id: doc, version_id: ^id, parent: parent, origin: origin, text: text} <- version,
         true <- is_binary(doc) and (is_nil(parent) or is_binary(parent)) and is_atom(origin) and is_binary(text) do
      {:ok, version}
    else
      _ -> {:error, :invalid_version}
    end
  end

  defp safe_term(binary) do
    {:ok, :erlang.binary_to_term(binary, [:safe])}
  rescue
    ArgumentError -> :error
  end

  defp new_id(prefix), do: prefix <> Base.encode16(:crypto.strong_rand_bytes(16), case: :lower)
end
