defmodule Knowledge.WebTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn

  test "health identifies the current node" do
    conn = conn(:get, "/api/health") |> Knowledge.Web.call([])
    assert conn.status == 200
    assert %{"node" => _, "nodes" => nodes} = Jason.decode!(conn.resp_body)
    assert %{"replication" => %{"state" => _, "nodes" => _}} = Jason.decode!(conn.resp_body)
    assert length(nodes) == 3
  end

  test "rejects an empty question without calling the model" do
    conn = conn(:post, "/api/ask", Jason.encode!(%{question: "  "}))
      |> put_req_header("content-type", "application/json")
      |> Knowledge.Web.call([])
    assert conn.status == 400
    assert %{"error" => _} = Jason.decode!(conn.resp_body)
  end

  test "rejects missing uploads" do
    conn = conn(:post, "/api/documents", "") |> Knowledge.Web.call([])
    assert conn.status == 400
  end
end
