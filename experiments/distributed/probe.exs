# Run only in cluster.py's private Compose project. The probe is a separate
# BEAM process in container B. No application code or DETS file is patched.
defmodule Probe.Encoder do
  use Plug.Router
  plug(Plug.Parsers, parsers: [:json], json_decoder: Jason)
  plug(:match)
  plug(:dispatch)

  post "/api/embed" do
    [text] = conn.body_params["input"]
    send_resp(conn, 200, Map.fetch!(:persistent_term.get(:vectors), text))
  end

  # Only for the untimed HTTP warning check. No answer quality is measured here.
  post "/api/chat" do
    send_resp(conn, 200, Jason.encode!(%{message: %{content: "Control"}}))
  end
end

defmodule Probe do
  @a :"knowledge@node-a"
  @b :"knowledge@node-b"
  @c :"knowledge@node-c"
  @nodes [@a, @b, @c]

  defp call(n, mod, op, args), do: :rpc.call(n, mod, op, args, 15_000)

  defp await(f, tries \\ 120)
  defp await(_f, 0), do: raise("timed out waiting for the expected replica state")

  defp await(f, tries) do
    if f.() do
      :ok
    else
      Process.sleep(250)
      await(f, tries - 1)
    end
  end

  defp payload(d) do
    chunks = Enum.map(d["chunks"], &%{text: &1["text"], vector: &1["vector"]})
    true = Knowledge.Ingest.chunks(d["text"]) == Enum.map(chunks, & &1.text)

    %{
      version_id: d["id"],
      document_id: "document:" <> d["name"],
      parent: nil,
      origin: @b,
      text: d["text"],
      name: d["name"],
      chunks: chunks,
      embedding_model: "trigrams:1024"
    }
    |> :erlang.term_to_binary([:deterministic])
    |> Base.encode64()
  end

  defp seed(versions) do
    for n <- @nodes, do: [] = call(n, Knowledge.Store, :entries, [])

    for {id, payload} <- versions do
      {:ok, [_, _]} = call(@b, Knowledge.Replication, :put, [id, payload])
    end
  end

  defp inventory(stage, live, versions) do
    Map.new(live, fn n ->
      target =
        if stage in ["abc", "cold"] or (stage == "return" and n == @a) do
          Map.filter(versions, fn {id, _} -> n in Knowledge.Ring.owners(id) end)
        else
          versions
        end

      await(fn ->
        case call(n, Knowledge.Store, :entries, []) do
          entries when is_list(entries) ->
            found = Map.new(entries)

            if map_size(found) == map_size(target) and found != target do
              different = Enum.count(found, fn {id, value} -> value != target[id] end)
              raise "Unexpected inventory on #{n}: #{different} entries differ"
            end

            found == target

          _ ->
            false
        end
      end)

      {n, map_size(target)}
    end)
  end

  defp check_web(q, failures) do
    req =
      {~c"http://127.0.0.1:4000/api/ask", [], ~c"application/json",
       Jason.encode!(%{question: q["text"]})}

    {:ok, {{_, 200, _}, _, body}} =
      :httpc.request(:post, req, [timeout: 15_000], body_format: :binary)

    %{"answer" => "Control", "sources" => sources, "warnings" => warnings} = Jason.decode!(body)
    true = Enum.map(sources, & &1["id"]) == q["top"]
    true = length(warnings) == min(failures, 1)
    length(warnings)
  end

  # Use the public upload route after the final inventory comparison. The
  # extra file and its child never enter the benchmark corpus.
  defp check_upload(fixture) do
    policy = Enum.find(fixture["docs"], &(&1["name"] == "03_teletravail.txt"))
    [_, initial, changed] = policy["chunks"]

    :persistent_term.put(
      :vectors,
      Map.new([initial, changed], fn p ->
        {p["text"], Jason.encode!(%{embeddings: [p["vector"]]})}
      end)
    )

    multipart =
      "--boundary123\r\n" <>
        "Content-Disposition: form-data; name=\"file\"; filename=\"control.txt\"\r\n" <>
        "Content-Type: text/plain\r\n\r\n" <> initial["text"] <> "\r\n--boundary123--\r\n"

    request =
      {~c"http://127.0.0.1:4000/api/documents", [], ~c"multipart/form-data; boundary=boundary123",
       multipart}

    {:ok, {{_, 201, _}, _, body}} =
      :httpc.request(:post, request, [timeout: 15_000], body_format: :binary)

    %{"name" => "control.txt", "id" => id} = Jason.decode!(body)
    {:ok, first} = call(@c, Knowledge.Documents, :get, [id])
    true = first.origin == @b and first.text == initial["text"]
    true = hd(first.chunks).vector == initial["vector"]

    {:error, :not_origin_node} =
      call(@a, Knowledge.Documents, :new_version, [id, changed["text"]])

    {:ok, child, _} = call(@b, Knowledge.Documents, :new_version, [id, changed["text"]])
    true = child.parent == id and child.document_id == first.document_id
    true = hd(child.chunks).vector == changed["vector"]
    {:ok, ^first} = call(@a, Knowledge.Documents, :get, [id])
    {:ok, ^child} = call(@c, Knowledge.Documents, :get, [child.version_id])
    %{documents: docs, incomplete: false} = call(@a, Knowledge.Catalog, :list, [])
    [current] = Enum.filter(docs, &(&1.name == "control.txt"))
    true = current.id == child.version_id
    "upload_and_update"
  end

  # With only B active, a write to B and one missing owner must report an
  # error even though the local copy is durable. Check this last, in isolation.
  defp check_partial_write do
    id =
      Enum.find_value(1..100, fn i ->
        candidate = "write-check-#{i}"
        if @b in Knowledge.Ring.owners(candidate), do: candidate
      end)

    [peer] = Knowledge.Ring.owners(id) -- [@b]
    {:error, replies} = call(@b, Knowledge.Replication, :put, [id, "partial"])
    :ok = Keyword.fetch!(replies, @b)
    {:badrpc, _} = Keyword.fetch!(replies, peer)
    {:ok, "partial"} = call(@b, Knowledge.Store, :get, [id])
    "partial_write"
  end

  defp query(q, failures, mode) do
    {us, response} =
      :timer.tc(fn ->
        call(@b, Knowledge.Retrieval, :search_vector, [q["vector"], 5, mode])
      end)

    {:ok, %{sources: passages, failures: failed, conflicts: [], incompatible: 0}} = response
    true = length(failed) == failures
    ids = Enum.map(passages, & &1.id)
    true = ids == q["top"]
    {us, ids}
  end

  defp run_block(questions, clients, failures, mode) do
    {wall, times} =
      :timer.tc(fn ->
        questions
        |> Task.async_stream(&query(&1, failures, mode),
          max_concurrency: clients,
          timeout: 25_000
        )
        |> Enum.map(fn {:ok, {us, _ids}} -> us end)
      end)

    %{mode: mode, clients: clients, wall_us: wall, times_us: times}
  end

  # A separate experiment measures the delay *after* the hidden observer
  # learns about A's departure. No timed search runs during this experiment.
  def run("recovery", fixture) do
    study = System.fetch_env!("KB_STUDY_ID")
    true = String.starts_with?(study, "kb-study-")
    %{copies: initial} = run("abc", fixture)
    for n <- @nodes, do: ^study = call(n, System, :get_env, ["KB_STUDY_ID"])
    versions = Map.new(fixture["docs"], fn d -> {d["id"], payload(d)} end)

    outstanding =
      for n <- [@b, @c], {id, value} <- versions, n not in Knowledge.Ring.owners(id) do
        {n, id, value}
      end

    true = length(outstanding) == 15
    true = Node.monitor(@a, true)
    requested = System.monotonic_time(:microsecond)
    true = :rpc.cast(@a, :init, :stop, [])

    detected =
      receive do
        {:nodedown, @a} -> System.monotonic_time(:microsecond)
      after
        15_000 -> raise "Observer did not receive a disconnection notice"
      end

    samples = observe(outstanding, detected, [])
    copies = inventory("bc", [@b, @c], versions)

    %{
      stage: "recovery",
      initial: initial,
      copies: copies,
      samples: samples,
      notification_us: detected - requested
    }
  end

  def run(stage, fixture) do
    live =
      case stage do
        "abc" -> @nodes
        "bc" -> [@b, @c]
        stage when stage in ["b", "cold"] -> [@b]
        "return" -> @nodes
      end

    await(fn ->
      Enum.all?(live, fn n -> is_pid(call(n, Process, :whereis, [Knowledge.Store])) end)
    end)

    await(fn ->
      Enum.all?(live, fn n ->
        case call(n, Knowledge.FailureMonitor, :status, []) do
          %{nodes: seen, state: state} when state in ["complete", "incomplete"] ->
            Enum.sort(seen) == Enum.map(live, &to_string/1)

          _ ->
            false
        end
      end)
    end)

    qs =
      if stage == "cold" do
        Enum.map(fixture["questions"], &Map.put(&1, "top", &1["top_b"]))
      else
        fixture["questions"]
      end

    versions =
      Map.new(fixture["docs"], fn d ->
        actual = call(@b, Knowledge.Ring, :owners, [d["id"]])
        true = Enum.sort(Enum.map(actual, &String.last(to_string(&1)))) == d["owners"]
        {d["id"], payload(d)}
      end)

    if stage == "abc", do: seed(versions)
    copies = inventory(stage, live, versions)

    reads =
      versions
      |> Task.async_stream(
        fn {id, _} ->
          result = call(@b, Knowledge.Documents, :get, [id])

          if stage != "cold" or @b in Knowledge.Ring.owners(id) do
            {:ok, %{version_id: ^id}} = result
            1
          else
            {:error, {:no_available_copy, _}} = result
            0
          end
        end,
        max_concurrency: 4,
        timeout: 20_000
      )
      |> Enum.map(fn {:ok, found} -> found end)
      |> Enum.sum()

    :persistent_term.put(
      :vectors,
      Map.new(qs, fn q ->
        {q["text"], Jason.encode!(%{embeddings: [q["vector"]]})}
      end)
    )

    {:ok, _} = Plug.Cowboy.http(Probe.Encoder, [], ip: {127, 0, 0, 1}, port: 11534)
    failures = 3 - length(live)
    warnings = check_web(hd(qs), failures)
    # The same node calls and ranking code are used for both schedules.
    # No timings include model inference or the web warning check.
    settings = [{:sequential, 1}, {:concurrent, 1}, {:sequential, 4}, {:concurrent, 4}]

    runs =
      if stage in ["return", "cold"] or System.get_env("CHECK_ONLY") == "1" do
        for mode <- [:sequential, :concurrent], do: query(hd(qs), failures, mode)
        []
      else
        for {mode, clients} <- settings, do: run_block(qs, clients, failures, mode)

        for i <- 1..6,
            {mode, clients} <- if(rem(i, 2) == 1, do: settings, else: Enum.reverse(settings)) do
          run_block(qs, clients, failures, mode)
        end
      end

    ^copies = inventory(stage, live, versions)

    # Save an untimed pass after the workload. The control uses B's own
    # 39 passages, whereas the other stages use the full set of 72.
    rankings =
      for q <- qs do
        {_us, ids} = query(q, failures, :concurrent)
        ids
      end

    extra_check =
      case stage do
        "return" -> check_upload(fixture)
        "cold" -> check_partial_write()
        _ -> nil
      end

    %{
      stage: stage,
      copies: copies,
      warnings: warnings,
      reads: reads,
      rankings: rankings,
      extra_check: extra_check,
      failed_nodes_per_query: failures,
      blocks: runs
    }
  end

  defp observe(outstanding, start, previous) do
    missing =
      Enum.reject(outstanding, fn {n, id, value} ->
        case call(n, Knowledge.Store, :get, [id]) do
          {:ok, ^value} -> true
          :error -> false
          other -> raise "Unexpected reply from #{n}: #{inspect(other, limit: 1)}"
        end
      end)

    us = System.monotonic_time(:microsecond) - start
    counts = Enum.frequencies_by(missing, &elem(&1, 0))
    sample = %{elapsed_us: us, missing_b: counts[@b] || 0, missing_c: counts[@c] || 0}

    cond do
      missing == [] ->
        Enum.reverse([sample | previous])

      us > 60_000_000 ->
        raise "The two inventories are still incomplete after 60 seconds"

      true ->
        Process.sleep(100)
        observe(missing, start, [sample | previous])
    end
  end
end

{:ok, _} = Application.ensure_all_started(:plug_cowboy)
{:ok, _} = Application.ensure_all_started(:inets)
[stage] = System.argv()
result = Probe.run(stage, Jason.decode!(File.read!("/probe/fixture.json")))
IO.puts("RESULT " <> Jason.encode!(result))
