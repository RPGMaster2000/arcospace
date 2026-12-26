"""Refresh scheduling weights from extracted CI shard summaries."""
import argparse
import json
import math
from collections import defaultdict
from pathlib import Path
from statistics import median

from regression_support import COSTS
from run_regressions import discover
from run_rendered_regressions import SUITES


def refresh(costs, suites, summaries):
    samples = defaultdict(list)
    for summary in summaries:
        suite = summary["suite"]
        if not summary["complete"] or summary["focused"] or suite not in suites:
            continue
        for run in summary["runs"]:
            name = run["name"]
            if name not in suites[suite] or run["status"] != "passed" or not run.get("test_completed"):
                continue
            seconds = run["seconds"]
            if math.isfinite(seconds) and seconds > 0:
                samples[suite, name].append(seconds)
    if not samples:
        raise ValueError("No successful test timings in complete, unfocused shards")
    for (suite, name), values in samples.items():
        costs.setdefault(suite, {})[name] = round(median(values), 2)
    return {suite: {name: costs[suite][name] for name in sorted(names) if name in costs.get(suite, {})}
            for suite, names in suites.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, nargs="+", help="directories containing summary.json files")
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[1]
    suites = {"headless": [p.stem for p in discover(project)], **SUITES}
    paths = {p.resolve() for folder in args.results for p in folder.rglob("summary.json")}
    summaries = (json.loads(p.read_text(encoding="utf-8")) for p in sorted(paths))
    updated = refresh(json.loads(COSTS.read_text(encoding="utf-8")), suites, summaries)
    COSTS.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
