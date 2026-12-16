defmodule Knowledge.Ingest do
  @moduledoc "Découpe un document en passages bornés avant indexation."
  @chunk_chars 1200

  def chunks(text) do
    text
    |> String.split(~r/\R\s*\R/u, trim: true)
    |> Enum.flat_map(&split_long/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  def create(name, text) do
    chunks = chunks(text)
    if chunks == [] do
      {:error, :empty_document}
    else
      with {:ok, vectors} <- Knowledge.Ollama.embed(chunks) do
        entries = Enum.zip(chunks, vectors) |> Enum.map(fn {text, vector} -> %{text: text, vector: vector} end)
        Knowledge.Documents.create_indexed(name, text, entries)
      end
    end
  end

  defp split_long(text) do
    if String.length(text) <= @chunk_chars do
      [text]
    else
      {first, rest} = String.split_at(text, @chunk_chars)
      [first | split_long(rest)]
    end
  end
end
