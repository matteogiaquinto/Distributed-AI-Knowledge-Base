defmodule Knowledge.Web do
  use Plug.Router

  plug Plug.Static, at: "/", from: "frontend/dist", only: ~w(assets favicon.ico)
  plug Plug.Parsers, parsers: [:urlencoded, :multipart, :json], pass: ["application/json"],
    json_decoder: Jason, length: 2_200_000
  plug :match
  plug :dispatch

  get "/api/health" do
    json(conn, 200, %{node: to_string(node()), nodes: Enum.map(Knowledge.Ring.nodes(), &to_string/1),
      replication: Knowledge.FailureMonitor.status()})
  end

  get "/api/documents" do
    json(conn, 200, Knowledge.Catalog.list())
  end

  post "/api/documents" do
    case conn.body_params do
      %{"file" => %Plug.Upload{filename: filename, path: path}} ->
        with true <- String.ends_with?(String.downcase(filename), ".txt"),
             {:ok, text} <- File.read(path),
             true <- byte_size(text) <= 2_097_152 and String.valid?(text) and String.trim(text) != "" do
          case Knowledge.Ingest.create(Path.basename(filename), text) do
            {:ok, version, _} -> json(conn, 201, %{id: version.version_id, name: version.name})
            {:error, {:incomplete, id, _}} -> json(conn, 503, %{error: "Dépôt partiel : une copie peut exister. Réparation nécessaire.", version_id: id})
            {:error, reason} -> json(conn, 503, %{error: "Indexation indisponible : #{inspect(reason)}"})
          end
        else
          _ -> json(conn, 400, %{error: "Fichier TXT UTF-8 non vide de 2 Mo maximum requis."})
        end
      _ -> json(conn, 400, %{error: "Fichier manquant."})
    end
  end

  post "/api/ask" do
    case conn.body_params do
      %{"question" => q} when is_binary(q) and byte_size(q) > 0 and byte_size(q) <= 4_000 ->
        question = String.trim(q)
        if question == "" do
          json(conn, 400, %{error: "Question vide."})
        else
          answer(conn, question)
        end
      _ -> json(conn, 400, %{error: "Question invalide."})
    end
  end

  post "/api/repair" do
    case conn.body_params do
      %{"version_id" => id} when is_binary(id) ->
        case Knowledge.Repair.repair(id) do
          {:ok, _} -> json(conn, 200, %{status: "repaired", id: id})
          {:error, reason} -> json(conn, 503, %{error: "Réparation incomplète : #{inspect(reason)}"})
        end
      _ -> json(conn, 400, %{error: "Identifiant manquant."})
    end
  end

  get "/" do
    case File.read("frontend/dist/index.html") do
      {:ok, html} -> conn |> put_resp_content_type("text/html") |> send_resp(200, html)
      _ -> send_resp(conn, 503, "Construisez l'interface : voir README.md")
    end
  end

  match _ do
    json(conn, 404, %{error: "Route inconnue."})
  end

  defp answer(conn, question) do
    case Knowledge.Retrieval.search(question) do
      {:ok, result} ->
        result.sources
        |> Enum.map(fn source -> source.id |> String.split(":") |> Enum.take(2) |> Enum.join(":") end)
        |> Knowledge.Repair.repair_later()
        warnings = if result.failures != [] or result.conflicts != [] or result.incompatible > 0,
          do: ["Recherche potentiellement incomplète : nœud indisponible, copies divergentes ou index incompatible."], else: []
        case result.sources do
          [] -> json(conn, 200, %{answer: "Aucun passage pertinent n'a été trouvé dans les documents disponibles.", sources: [], warnings: warnings})
          sources ->
            case Knowledge.Ollama.answer(question, sources) do
              {:ok, answer} -> json(conn, 200, %{answer: String.replace(answer, "**", ""), sources: sources, warnings: warnings})
              {:error, reason} -> json(conn, 503, %{error: "Modèle indisponible : #{inspect(reason)}"})
            end
        end
      {:error, reason} -> json(conn, 503, %{error: "Recherche indisponible : #{inspect(reason)}"})
    end
  end

  defp json(conn, status, data), do: conn |> put_resp_content_type("application/json") |> send_resp(status, Jason.encode!(data))
end
