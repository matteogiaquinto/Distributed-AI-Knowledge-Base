"""Check the archived run and generate a deterministic, model-free search control."""
import argparse
import csv
import hashlib
import json
import math
import re
import statistics
import sys
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
RESULTS = APP / "experiments/caveman/results"
KEY = APP / "corpus/evaluation.md"


def read(name):
    return json.loads((RESULTS / (name + ".json")).read_text(encoding="utf-8"))


def sha(text):
    return hashlib.sha256(text.encode("utf-8")).digest()


# Reimplement the placement independently to check both snapshots against the ring.
RING = sorted((sha(f"node:knowledge@node-{n}:{i}"), n) for n in "abc" for i in range(32))


def owners(version):
    point = sha("document:" + version)
    clockwise = sorted(RING, key=lambda entry: (entry[0] < point, entry[0]))
    return sorted(list(dict.fromkeys(n for _, n in clockwise))[:2])


def documents(arm):
    records = read(arm + "_snapshot")["records"]
    groups = defaultdict(list)
    for row in records:
        groups[row["id"]].append(row)
    assert len(records) == 48 and len(groups) == 24
    result = []
    for key, (first, second) in sorted(groups.items()):
        assert sorted([first["node"][-1], second["node"][-1]]) == owners(key)
        assert {**first, "node": second["node"]} == second
        assert len(first["text"].encode("utf-8")) == first["text_bytes"]
        if arm == "normal":
            raw = (APP / "corpus/documents" / first["name"]).read_bytes().decode("utf-8")
            assert first["text"] == raw.replace("\r\n", "\n")
        result.append(first)
    assert len({r["name"] for r in result}) == 24
    return result


def questions():
    text = KEY.read_text(encoding="utf-8")
    assert sha(text).hex() == read("metadata")["evaluation_sha256"]
    # The archived answer log contains returned titles. Take the key from the original rubric.
    rows = re.findall(r"(?ms)^(\d+)\. \*\*(.+?)\*\*\s*\n\s*Attendu : .+?\n"
                      r"\s*Sources(?: contextuelles)? : ([^\n]+)", text)
    assert [int(n) for n, _, _ in rows] == list(range(1, 31))
    selected = [{"n": int(n), "text": q, "required": re.findall(r"`documents/([^`]+)`", files)}
                for n, q, files in rows[:29]]
    assert Counter(len(q["required"]) for q in selected[:25]) == {1: 20, 2: 5}
    return selected


def coverage(ranked):
    return [sum(set(q["required"]) <= set(ranked[q["n"]][:k]) for q in questions()[:25])
            for k in range(1, 6)]


def audit():
    answers = read("answers")["results"]
    decisions = read("manual_review")["assessments"]
    summary = read("summary")
    qs = questions()
    assert len(answers) == 58 and sorted(r["number"] for r in decisions) == list(range(1, 30))
    assert all(r[arm] in (0, 1) for r in decisions for arm in ("normal", "caveman"))
    assert [(r["number"], r["arm"]) for r in answers] == [
        (i, arm) for i in range(1, 30)
        for arm in (("normal", "caveman") if i % 2 else ("caveman", "normal"))]
    paired = Counter((r["normal"], r["caveman"]) for r in decisions)
    assert [paired[v] for v in [(1, 1), (1, 0), (0, 1), (0, 0)]] == [
        summary["paired"][k] for k in ["both", "normal_only", "caveman_only", "neither"]]
    print("Paired assessments (original, Caveman)", dict(paired))
    for arm in ("normal", "caveman"):
        docs = documents(arm)
        by_id = {r["id"]: r for r in docs}
        rows = sorted((r for r in answers if r["arm"] == arm), key=lambda r: r["number"])
        assert len(rows) == 29
        for row, q in zip(rows, qs):
            assert (row["number"], row["question"]) == (q["n"], q["text"])
            assert not row.get("error") and not row.get("warnings")
            assert len(row["sources"]) == len({s["id"] for s in row["sources"]}) == 5
            scores = [s["score"] for s in row["sources"]]
            assert scores == sorted(scores, reverse=True) and scores[-1] > 0
            for s in row["sources"]:
                key, index = s["id"].rsplit(":", 1)
                doc = by_id[key]
                chunks = [p.strip() for p in re.split(r"\n\s*\n", doc["text"]) if p.strip()]
                assert len(chunks) == doc["chunk_count"] and doc["name"] == s["title"]
                assert chunks[int(index)] == s["excerpt"]
        titles = {r["number"]: [s["title"] for s in r["sources"]] for r in rows}
        hits = coverage(titles)
        marks = [sum(r[arm] for r in decisions if a <= r["number"] <= b)
                 for a, b in [(1, 25), (26, 29)]]
        stats = dict(text_bytes=sum(d["text_bytes"] for d in docs),
                     payload_bytes_unique=sum(d["payload_bytes"] for d in docs),
                     dets_file_bytes=sum(read("storage")[arm]),
                     chunk_count=sum(d["chunk_count"] for d in docs),
                     sources_all=hits[-1], answer_correct=sum(marks),
                     median_seconds=statistics.median(r["elapsed_seconds"] for r in rows))
        for name, value in stats.items():
            assert value == summary["metrics"][arm][name], (arm, name, value)
        print(arm, stats)
        print("  Pairs", dict(Counter("".join(owners(d["id"])) for d in docs)))
        print("  Full source coverage at ranks 1 to 5", hits)
        print("  Strict passes (1 to 25, 26 to 29)", marks)
        by_count = Counter((len(qs[r["number"] - 1]["required"]), r[arm])
                           for r in decisions if r["number"] <= 25)
        print("  Counts by (required titles, strict pass)", dict(by_count))
        if arm == "normal":
            # All 24 first chunks consist of the title, status and revision date.
            assert all(re.fullmatch(r"Document : [^\n]+\nStatut : [^\n]+", d["text"].split("\n\n")[0])
                       for d in docs)
            body = {r["number"]: [s["title"] for s in r["sources"] if not s["id"].endswith(":0")]
                    for r in rows}
            print("  Excluding headings at original ranks", [
                sum(set(q["required"]) <= {s["title"] for s in rows[q["n"] - 1]["sources"][:k]
                                            if not s["id"].endswith(":0")} for q in qs[:25])
                for k in range(1, 6)])
            print("  Missing body text", [q["n"] for q in qs[:25]
                                            if set(q["required"]) - set(body[q["n"]])])


def encode(text):
    # A lexical control, independent of the archived model scores and answer keys.
    text = " ".join(unicodedata.normalize("NFC", text).lower().split())
    vector = [0.0] * 1024
    for i in range(len(text) - 2):
        slot = int.from_bytes(sha(text[i:i+3])[:2], "big") % len(vector)
        vector[slot] += 1.0
    return vector


def cosine(a, b):
    return sum(x*y for x, y in zip(a, b)) / math.sqrt(sum(x*x for x in a) * sum(y*y for y in b))


def fixture():
    docs, qs = documents("normal"), questions()
    passages = {}
    for doc in docs:
        chunks = [p.strip() for p in doc["text"].split("\n\n") if p.strip()]
        assert len(chunks) == doc["chunk_count"] == 3 and max(map(len, chunks)) < 1200
        doc["chunks"] = [{"text": p, "vector": encode(p)} for p in chunks]
        doc["owners"] = owners(doc["id"])
        for i, chunk in enumerate(doc["chunks"]):
            passages[doc["id"] + ":" + str(i)] = (doc["name"], chunk["vector"])
    ranks = {}
    initial_b = {d["name"] for d in docs if "b" in d["owners"]}
    assert len(initial_b) == 13
    for q in qs:
        q["vector"] = encode(q["text"])
        scores = sorted(((cosine(q["vector"], v), key) for key, (_, v) in passages.items()),
                        reverse=True)
        assert scores[4][0] > 0 and all(scores[i][0] > scores[i+1][0] for i in range(5))
        q["top"] = [key for _, key in scores[:5]]
        local = [(score, key) for score, key in scores if passages[key][0] in initial_b]
        assert local[4][0] > 0 and all(local[i][0] > local[i+1][0] for i in range(5))
        q["top_b"] = [key for _, key in local[:5]]
        ranks[q["n"]] = [passages[k][0] for k in q["top"]]
    return {"docs": docs, "questions": qs, "coverage": coverage(ranks)}


def first_rank(required, titles):
    seen = set()
    for rank, title in enumerate(titles, 1):
        seen.add(title)
        if set(required) <= seen:
            return rank
    return "miss"


def export_questions(path, data):
    """One row per paired question. Keep the original order when ignoring headings."""
    names = {d["id"]: d["name"] for d in data["docs"]}
    sources = {(r["number"], r["arm"]): r["sources"] for r in read("answers")["results"]}
    reviews = {r["number"]: r for r in read("manual_review")["assessments"]}
    with path.open("x", newline="", encoding="utf-8-sig") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["number", "question", "required_files", "original_rank",
                         "excluding_headings_rank", "trigram_rank", "caveman_rank",
                         "original_accepted", "caveman_accepted", "original_reason", "caveman_reason"])
        for q in data["questions"]:
            i = q["n"]
            rev = reviews[i]
            required = q["required"] if i <= 25 else []
            original = sources[i, "normal"]
            rankings = [
                [s["title"] for s in original],
                [None if s["id"].endswith(":0") else s["title"] for s in original],
                [names[k.rsplit(":", 1)[0]] for k in q["top"]],
                [s["title"] for s in sources[i, "caveman"]],
            ]
            ranks = [first_rank(required, titles) if required else "" for titles in rankings]
            writer.writerow([i, q["text"], " | ".join(required), *ranks, rev["normal"],
                             rev["caveman"], rev["normal_reason"], rev["caveman_reason"]])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", type=Path, help="write the question-level comparison to a new file")
    args = parser.parse_args()
    if not __debug__:
        sys.exit("Run Python without -O to enable verification.")
    audit()
    data = fixture()
    print("Trigram control, full source coverage at ranks 1 to 5", data["coverage"])
    if args.csv:
        export_questions(args.csv, data)
