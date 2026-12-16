"""Reproduce the storage and search experiment on three isolated Docker services."""
import argparse
import json
import math
import shlex
import shutil
import statistics
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

from corpus import APP, HERE, fixture


SETTINGS = [("sequential", 1), ("concurrent", 1), ("sequential", 4), ("concurrent", 4)]
STAGES = {
    "abc": {"a": 15, "b": 13, "c": 20},
    "bc": {"b": 24, "c": 24},
    "b": {"b": 24},
    "return": {"a": 15, "b": 24, "c": 24},
}


def verify(run, data, timed=True):
    questions = data["questions"]
    assert [stage["stage"] for stage in run["stages"]] == list(STAGES)
    assert run["coverage"] == data["coverage"]
    cold = run["control"]
    assert cold["stage"] == "cold" and cold["copies"] == {"knowledge@node-b": 13}
    assert cold["reads"] == 13 and cold["warnings"] == 1
    assert cold["failed_nodes_per_query"] == 2 and not cold["blocks"]
    assert cold["rankings"] == [q["top_b"] for q in questions]
    assert cold["extra_check"] == "partial_write"
    assert run["stages"][-1]["extra_check"] == "upload_and_update"
    for stage in run["stages"]:
        targets = STAGES[stage["stage"]]
        assert stage["copies"] == {"knowledge@node-" + n: count for n, count in targets.items()}
        assert stage["rankings"] == [q["top"] for q in questions]
        assert stage["failed_nodes_per_query"] == 3 - len(targets)
        assert stage["warnings"] == int(len(targets) != 3)
        assert stage["reads"] == 24
        if not timed or stage["stage"] == "return":
            assert not stage["blocks"]
            continue
        order = [(b["mode"], b["clients"]) for b in stage["blocks"]]
        assert order == (SETTINGS + list(reversed(SETTINGS))) * 3
        for block in stage["blocks"]:
            times = block["times_us"]
            assert len(times) == len(questions) == 29
            assert min(times) > 0 and max(times) <= block["wall_us"]


def metrics(stages, mode, clients):
    blocks = [b for stage in stages for b in stage["blocks"]
              if (b["mode"], b["clients"]) == (mode, clients)]
    values = sorted(t for block in blocks for t in block["times_us"])
    n = len(values)
    return {
        "count": n,
        "median": statistics.median(values) / 1000,
        "p95": values[math.ceil(.95 * n) - 1] / 1000,
        "rate": n * 1e6 / sum(block["wall_us"] for block in blocks),
    }


def report(runs):
    data = fixture()
    for run in runs:
        verify(run, data)
    print(len(runs), "deployment(s) verified, including upload, update and partial write")
    cold = runs[0]["control"]
    print("B restarted alone, readable versions", cold["reads"], "of 24")
    changed = sum(ids != q["top"] for ids, q in zip(cold["rankings"], data["questions"]))
    print("Top-five lists changed with the original contents of B alone", changed, "of 29")
    print("All required document titles in the first 1 to 5 passages", data["coverage"])
    total = 0
    for stages in zip(*(run["stages"] for run in runs)):
        first = stages[0]
        print(first["stage"], first["copies"], "HTTP warnings", first["warnings"])
        if first["stage"] == "return":
            continue
        for mode, clients in SETTINGS:
            stats = metrics(stages, mode, clients)
            total += stats["count"]
            separate = [round(metrics([s], mode, clients)["median"], 1) for s in stages]
            print(f'  {mode}, {clients} in flight, {stats["count"]} searches, '
                  f'median {stats["median"]:.1f} ms, p95 {stats["p95"]:.1f} ms, '
                  f'{stats["rate"]:.1f} searches/s, individual medians {separate}')
    print("Total measured searches", total)


def command(*args, capture=False):
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE if capture else None)
    if result.returncode and capture:
        print(result.stdout, file=sys.stderr)
    result.check_returncode()
    return result.stdout


def measure(image, folder, check_only, control=False, recovery=False):
    folder.mkdir()
    data = fixture()
    (folder / "fixture.json").write_text(json.dumps(data), encoding="utf-8")
    shutil.copyfile(HERE / "probe.exs", folder / "probe.exs")
    project = "kb-study-" + uuid.uuid4().hex[:12]
    template = json.loads(command("docker", "compose", "-p", project, "-f", str(APP / "compose.yaml"),
                                  "config", "--format", "json", capture=True))
    # Keep the project host names and entry points. This run has private data
    # directories, no published host ports and no dependency on an Ollama server.
    services = {}
    for name in ("node-a", "node-b", "node-c"):
        spec = template["services"][name]
        local = folder / name
        local.mkdir()
        mounts = [f"{local}:/data", f"{APP / 'lib'}:/app/lib:ro",
                  f"{APP / 'test'}:/app/test:ro"]
        if name == "node-b":
            for filename in ("fixture.json", "probe.exs"):
                mounts.append(f"{folder / filename}:/probe/{filename}:ro")
        services[name] = {key: spec[key] for key in ("hostname", "command", "working_dir")}
        services[name]["command"] = ["sh", "-c", "mix compile --force && exec " + shlex.join(spec["command"])]
        services[name].update(image=image, volumes=mounts, environment={
            **spec["environment"], "KB_STUDY_ID": project, "OLLAMA_URL": "http://127.0.0.1:11534",
            "OLLAMA_EMBED_MODEL": "trigrams:1024", "OLLAMA_CHAT_MODEL": "control"})
    config = folder / "study.json"
    config.write_text(json.dumps({"services": services}), encoding="utf-8")
    compose = ["docker", "compose", "-p", project, "-f", str(config)]

    def probe(stage, skip_times=check_only):
        print(f"Checking {stage} ...", flush=True)
        # In particular after a cold restart, wait for the application VM
        # before loading any of its compiled modules into the hidden probe.
        command(*compose, "exec", "-T", "node-b", "sh", "-c",
                "for i in $(seq 1 90); do epmd -names 2>/dev/null | grep -q '^name knowledge ' "
                "&& exit 0; sleep 1; done; exit 1")
        logs = command(*compose, "exec", "-T", "-e", f"CHECK_ONLY={int(skip_times)}",
                       "node-b", "elixir", "--hidden", "--sname", "probe@node-b",
                       "--cookie", "projet_secret", "-S", "mix", "run", "--no-start", "--no-compile",
                       "/probe/probe.exs", stage, capture=True)
        [out] = [json.loads(s[7:]) for s in logs.splitlines() if s.startswith("RESULT ")]
        print(out["copies"], flush=True)
        return out

    try:
        command(*compose, "up", "-d", "--no-build", "--pull", "never")
        versions = command(*compose, "exec", "-T", "node-b", "elixir", "--version", capture=True)
        if recovery:
            return probe("recovery", skip_times=True)
        stages = [probe("abc")]
        if control:
            # Stop B first so that it cannot acquire copies while its two
            # neighbours shut down. Restart only B, using its original volume.
            command(*compose, "stop", "-t", "5", "node-b")
            command(*compose, "stop", "-t", "5", "node-a", "node-c")
            command(*compose, "start", "node-b")
            return probe("cold")
        command(*compose, "stop", "-t", "5", "node-a")
        stages.append(probe("bc"))  # fails unless both inventories match all payloads
        command(*compose, "stop", "-t", "5", "node-c")
        stages.append(probe("b"))
        command(*compose, "start", "node-c")
        probe("bc", skip_times=True)
        command(*compose, "start", "node-a")
        stages.append(probe("return"))
        return {"runtime": versions.strip(), "coverage": data["coverage"], "stages": stages}
    except Exception:
        command(*compose, "logs", "--tail", "30")
        raise
    finally:
        command(*compose, "down", "-t", "5")


def show_recovery(trials):
    durations = []
    for trial in trials:
        assert trial["stage"] == "recovery" and trial["notification_us"] >= 0
        for key, name in [("initial", "abc"), ("copies", "bc")]:
            assert trial[key] == {"knowledge@node-" + n: c for n, c in STAGES[name].items()}
        previous = (0, 11, 4)
        for sample in trial["samples"]:
            us, b, c = (sample[key] for key in ("elapsed_us", "missing_b", "missing_c"))
            assert us > previous[0] and 0 <= b <= previous[1] and 0 <= c <= previous[2]
            previous = us, b, c
        assert previous[1:] == (0, 0)
        durations.append(previous[0] / 1e6)
    print("Seconds from observer notification to all 15 copies seen", durations)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check-only", action="store_true", help="run the fault scenario without timing blocks")
    action.add_argument("--recovery-trials", type=int, metavar="N",
                        help="measure automatic repair on N fresh deployments")
    parser.add_argument("--image", help="reuse an image already built from the project Dockerfile")
    action.add_argument("--read", type=Path, help="verify a saved JSON file or directory of trials without Docker")
    parser.add_argument("--output", type=Path, default=Path("new-run.json"))
    args = parser.parse_args()
    if not __debug__:
        sys.exit("Run Python without -O to enable verification.")
    if args.read:
        paths = sorted(args.read.glob("*.json")) if args.read.is_dir() else [args.read]
        if not paths:
            sys.exit(f"No trial files in {args.read}.")
        saved = [json.loads(path.read_text(encoding="utf-8")) for path in paths]
        runs = [run for run in saved if "recovery" not in run]
        if runs:
            report(runs)
        for item in saved:
            if "recovery" in item:
                assert item["recovery"]
                show_recovery(item["recovery"])
        return
    if args.recovery_trials is not None and args.recovery_trials < 1:
        parser.error("Choose at least one trial.")
    if not args.check_only and args.output.exists():
        sys.exit(f"Choose a new output path. {args.output} already exists.")
    if not args.image:
        args.image = "distributed-kb-study:local"
        command("docker", "build", "-t", args.image, str(APP))
    with tempfile.TemporaryDirectory(prefix="kb-study-") as tmp:
        if args.recovery_trials:
            run = {"recovery": [measure(args.image, Path(tmp) / str(i), True, recovery=True)
                                for i in range(args.recovery_trials)]}
        else:
            run = measure(args.image, Path(tmp) / "main", args.check_only)
            run["control"] = measure(args.image, Path(tmp) / "control", True, control=True)
    if args.check_only:
        verify(run, fixture(), timed=False)
        print("Replica contents, reads, rankings, uploads, partial writes and warnings verified.")
        return
    if args.recovery_trials:
        show_recovery(run["recovery"])
    else:
        report([run])
    with args.output.open("x", encoding="utf-8") as stream:
        json.dump(run, stream, indent=2)
        stream.write("\n")


if __name__ == "__main__":
    main()
