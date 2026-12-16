defmodule Knowledge.Application do
  use Application

  @impl true
  def start(_type, _args) do
    children = [Knowledge.Store, {Task.Supervisor, name: Knowledge.RepairSupervisor}, Knowledge.FailureMonitor] ++ web_children()

    Supervisor.start_link(children, strategy: :one_for_one)
  end

  defp web_children do
    case System.get_env("WEB_PORT") do
      nil -> []
      "" -> []
      port -> [{Plug.Cowboy, scheme: :http, plug: Knowledge.Web, options: [port: String.to_integer(port)]}]
    end
  end
end

defmodule Knowledge.Store do
  use GenServer

  # Chaque nœud utilise son propre fichier DETS.
  def start_link(_opts) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  # Ajoute ou remplace un document.
  def put(id, text) do
    GenServer.call(__MODULE__, {:put, id, text})
  end

  # Récupère un document par son identifiant.
  def get(id) do
    GenServer.call(__MODULE__, {:get, id})
  end

  # These operations support recovery of missing, unchanged copies.
  def entries, do: GenServer.call(__MODULE__, :entries)
  def restore_if_missing(id, text), do: GenServer.call(__MODULE__, {:restore_if_missing, id, text})

  # Recherche les documents contenant le texte demandé.
  def search(query) do
    GenServer.call(__MODULE__, {:search, query})
  end

  @impl true
  def init(_opts) do
    data_dir = System.get_env("KNOWLEDGE_DATA_DIR", "./data")
    path = Path.join(data_dir, "documents.dets")

    with :ok <- File.mkdir_p(data_dir),
         {:ok, table} <- :dets.open_file(:knowledge_documents, file: String.to_charlist(path), type: :set) do
      {:ok, table}
    else
      error -> {:stop, {:storage_open_failed, error}}
    end
  end

  @impl true
  def handle_call({:put, id, text}, _from, table) do
    result =
      with :ok <- :dets.insert(table, {id, text}),
           :ok <- :dets.sync(table) do
        :ok
      end

    {:reply, result, table}
  end

  @impl true
  def handle_call({:get, id}, _from, table) do
    result =
      case :dets.lookup(table, id) do
        [{^id, text}] -> {:ok, text}
        [] -> :error
      end

    {:reply, result, table}
  end

  @impl true
  def handle_call(:entries, _from, table) do
    entries = :dets.foldl(fn entry, acc -> [entry | acc] end, [], table)
    {:reply, entries, table}
  end

  @impl true
  def handle_call({:restore_if_missing, id, text}, _from, table) do
    result =
      case :dets.lookup(table, id) do
        [] ->
          with :ok <- :dets.insert(table, {id, text}),
               :ok <- :dets.sync(table), do: :ok

        [{^id, ^text}] -> :ok
        [{^id, _other}] -> {:error, :conflicting_copy}
      end

    {:reply, result, table}
  end

  @impl true
  def handle_call({:search, query}, _from, table) do
    query = String.downcase(query)

    results =
      :dets.foldl(fn document, acc -> [document | acc] end, [], table)
      |> Enum.flat_map(fn {id, payload} ->
        case Knowledge.Documents.search_text(id, payload) do
          {:ok, text} -> [{id, text}]
          :error -> []
        end
      end)
      |> Enum.filter(fn {_id, text} ->
        String.contains?(String.downcase(text), query)
      end)
      |> Enum.sort()

    {:reply, results, table}
  end

  @impl true
  def terminate(_reason, table) do
    :dets.close(table)
  end
end
