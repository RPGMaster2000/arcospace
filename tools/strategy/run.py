"""Launch isolated engine processes. A Godot assertion can leave exit status zero."""
import argparse
import concurrent.futures
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
FIRST = 81250
COUNT = 50
BUDGET_ARMS = {"D": 2, "F": 1, "G": 2, "H": 0}
OUT = ROOT / ".godot/strategy4"


def run(job):
    godot, arm, first, count = job
    path = OUT / f"{arm}-{first}.jsonl"
    log = path.with_suffix(".log")
    with log.open("wb") as stream:
        result = subprocess.run([
            godot, "--headless", "--single-threaded-scene", "--quit-after", "2", "--path", str(ROOT),
            "--log-file", str(path.with_suffix(".engine.log")),
            "--script", "res://tools/strategy/study.gd", "--",
            str(path), arm, str(first), str(count), "0",
        ], stdout=stream, stderr=subprocess.STDOUT, timeout=1800)
    if result.returncode or b"ERROR:" in log.read_bytes():
        raise RuntimeError(log.read_text(errors="replace")[:2000])
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
    expected = count * (7 if arm in "CE" else 42)
    if arm in BUDGET_ARMS:
        expected = 6 * sum((seed // 5 + 2 * t) % 5 == BUDGET_ARMS[arm]
                           for seed in range(first, first + count) for t in range(7))
    if len(rows) != expected:
        raise RuntimeError(f"Incomplete shard {path}")
    print(path.name, len(rows), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--workers", type=int, default=5)
    parser.add_argument("--arms", default="AB")
    parser.add_argument("--validate", action="store_true")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    first, count = (78101, 1) if args.validate else (FIRST, COUNT)
    jobs = [(args.godot, arm, start, min(5, first + count - start))
            for start in range(first, first + count, 5) for arm in args.arms]
    with concurrent.futures.ThreadPoolExecutor(args.workers) as pool:
        list(pool.map(run, jobs))
    if args.validate and "A" in args.arms and "B" in args.arms:
        left, right = [[json.loads(line) for line in
                        (OUT / f"{arm}-{first}.jsonl").read_text(encoding="utf-8").splitlines()]
                       for arm in "AB"]
        for a, b in zip(left, right):
            if a["ship"] != "Titania" and dict(a, arm="B") != b:
                raise RuntimeError(f"Control mismatch {a['ship']} {a['tactic']}")
        print("Matched validation controls")
