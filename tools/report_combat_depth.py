"""Rebuild the published combat study from the paired Godot JSONL streams."""
import argparse
import csv
import json
from collections import Counter, defaultdict
from itertools import product
from pathlib import Path
from statistics import mean

SHIPS = ("Endeavour", "Thunderbolt", "Titania", "Ganymede", "Callisto", "Orion")
PILOTS = ("mixed", "attack", "defend", "supply", "trap")
FRONTS = ("pass", "focus", "pair", "spread", "support")
ROUTES = ("rush", "mixed", "defensive")
STAGES = ("opening", "raider", "fortress", "elite", "boss")
MATRICES = {
    "space": (range(41, 49), SHIPS, PILOTS, STAGES),
    "growth": (range(61, 73), SHIPS, PILOTS, ("fortress", "elite"), (0, 3)),
    "ground": (range(41, 53), SHIPS, FRONTS, (0, 1)),
    "route": (range(41, 49), SHIPS, ROUTES),
    "liberation": (range(41, 49), SHIPS, ("liberation",)),
}
OUTCOMES = ("win_hull", "loss_hull", "win_systems", "loss_systems",
            "draw_hull", "draw_systems", "round_limit")


def load(folder, mode):
    expected = set(product(*MATRICES[mode]))
    log = (folder / f"{mode}.log").read_text()
    marker = f"Completed seed {max(MATRICES[mode][0])} rows {len(expected)}"
    if "ERROR:" in log or marker not in log.splitlines():
        raise ValueError(f"{folder}/{mode} engine error or incomplete run")
    rows = {}
    with (folder / f"{mode}.jsonl").open() as stream:
        for line in stream:
            row = json.loads(line)
            key = (row["seed"], row.get("ship", row.get("player")), row["policy"])
            if mode in ("space", "growth"):
                key += (row["stage"],)
                if mode == "growth":
                    key += (row["upgrades"],)
                elif row["upgrades"] != (3 if row["stage"] in ("elite", "boss") else 0):
                    raise ValueError(f"{key} unexpected upgrade count")
            if mode == "ground":
                key += (row["level"],)
            if key not in expected:
                raise ValueError(f"{mode} duplicate or unexpected row {key}")
            expected.remove(key)
            if mode in ("route", "liberation"):
                result = row["status"]
                valid = ("boss_ready", "home_lost", "route_limit", *OUTCOMES)
                if result == "boss_ready" and (row["boss_outcome"] not in OUTCOMES
                        or row["emp_outcome"] not in (*OUTCOMES, "emp_escape")):
                    raise ValueError(f"{key} invalid boss result")
            else:
                result = row["outcome"]
                valid = ("VICTORY", "DEFEAT", "round_limit") if mode == "ground" else OUTCOMES
            if result not in valid:
                raise ValueError(f"{key} unexpected result {result}")
            rows[key] = row
    if expected:
        raise ValueError(f"{folder}/{mode} missing {len(expected)} rows")
    return rows


def pair(folder_a, folder_b, mode):
    before, after = load(folder_a, mode), load(folder_b, mode)
    for key, row in before.items():
        fields = ("layout",) if mode in ("route", "liberation") else ("enemy", "modifier")
        if any(row.get(k) != after[key].get(k) for k in fields):
            raise ValueError(f"{key} scenario mismatch")
    return list(before.values()), [after[k] for k in before]


def table(title, header, pair_rows, groups, metrics):
    print(f"\n## {title}\n")
    print("| Group | n | " + " | ".join(header.split(",")) + " |")
    print("|---|---:|" + "---:|" * len(header.split(",")))
    for label, criteria in groups:
        subsets = [[r for r in rows if all(r[k] == v for k, v in criteria.items())]
                   for rows in pair_rows]
        cells = [f"{a} → {b}" for a, b in zip(*(metrics(g) for g in subsets))]
        print(f"| {label} | {len(subsets[0])} | " + " | ".join(cells) + " |")


def by(key, values):
    return [(v, {key: v}) for v in values]


def avg(rows, get):
    return f"{mean(get(r) for r in rows):.2f}"


def space(rows):
    return (sum(r["outcome"].startswith("win_") for r in rows),
            avg(rows, lambda r: r["rounds"]), avg(rows, lambda r: r["final_hull"][0]),
            avg(rows, lambda r: r["dead_hands"][0]),
            sum(r["rounds"] > 40 for r in rows), sum(r["outcome"] == "round_limit" for r in rows))


def damage(rows):
    return [avg(rows, lambda r: r["flows"][side][field]) for side in range(2)
            for field in ("hull_dealt", "hull_restored", "shields_gained")]


def ground(rows):
    return (sum(r["outcome"] == "VICTORY" for r in rows), avg(rows, lambda r: r["rounds"]),
            avg(rows, lambda r: sum(r["health"])), avg(rows, lambda r: r["lost"]),
            avg(rows, lambda r: r["hits"][0]), avg(rows, lambda r: r["volley"][0]),
            sum(r["wasted"] for r in rows), sum(r["outcome"] == "round_limit" for r in rows))


def route(rows):
    ready = [r for r in rows if r["status"] == "boss_ready"]
    return (len(ready), sum(r["battles"] for r in rows), sum(r["liberations"] for r in rows),
            sum(r["repairs"] for r in rows),
            sum(r["upgrades"] for r in rows), avg(ready, lambda r: r["hull"]) if ready else "—",
            sum(r["boss_outcome"].startswith("win_") for r in ready),
            sum(r["boss_outcome"] == "round_limit" for r in ready),
            sum(r["emp_outcome"] == "emp_escape" for r in ready))


def cards(path, paired):
    fields = ("drawn", "held_turns", "affordable", "played", "discarded", "target_hull",
              "hull_gain", "shield_gain", "family_net", "armed", "activated", "trap_hull")
    with path.open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["build", "side", "identity", "name", *fields])
        for build, rows in zip(("before", "after"), paired):
            for side, source in enumerate(("cards", "enemy_cards")):
                totals = defaultdict(Counter)
                for row in rows:
                    for group in (row[source], row["traps"][side]):
                        for identity, item in group.items():
                            totals[identity, item["name"]].update({k: item[k] for k in fields if k in item})
                for (identity, name), counts in sorted(totals.items()):
                    writer.writerow([build, source, identity, name, *(counts.get(k, "") for k in fields)])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--cards", type=Path)
    args = parser.parse_args()
    data = {m: pair(args.before, args.after, m) for m in MATRICES}
    if args.cards:
        cards(args.cards, data["space"])
    print("# Paired combat results\n\n[Methods and interpretation](combat-depth.md). "
          "Each cell shows base → candidate. Counts include all attempts. Rounds, final player Hull "
          "or Health, turns without a payable card, lanes lost and damage are means. "
          "Limit cases stay in the means at 100 rounds. Groups overlap across breakdowns.")
    header = "Wins,Rounds,Hull,No pay,Over 40,Limits"
    all_rows = [("All", {})]
    stages = all_rows + by("stage", STAGES)
    table("Space encounters", header, data["space"], stages, space)
    table("Space pilot", header, data["space"], by("policy", PILOTS), space)
    table("Space ship", header, data["space"], by("player", SHIPS), space)
    table("Space outcomes", ",".join(OUTCOMES), data["space"], stages,
          lambda g: [sum(r["outcome"] == result for r in g) for result in OUTCOMES])
    table("Space card resolution per battle", "Player hit,Healed,Shield gain,Enemy hit,Healed,Shield gain",
          data["space"], stages, damage)
    table("Fixed opponents by upgrades", header, data["growth"],
          [(f"{s} +{n}", {"stage": s, "upgrades": n}) for s, n in product(STAGES[2:4], (0, 3))], space)
    groups = all_rows + by("policy", FRONTS) + [("Stock", {"level": 0}), ("Upgraded", {"level": 1})] + by("player", SHIPS)
    groups += by("enemy", sorted({r["enemy"] for r in data["ground"][0]}))
    table("Planetary Assault", "Wins,Rounds,Health,Lost,Order hit,Volley hit,Wasted,Limits",
          data["ground"], groups, ground)
    journeys = [a + b for a, b in zip(data["route"], data["liberation"])]
    table("Starfront routes", "Ready,Contacts won,Liberated,Repairs,Upgrades,Mean ready Hull,Boss wins,Boss limits,EMP escapes",
          journeys, by("policy", (*ROUTES, "liberation")), route)


if __name__ == "__main__":
    main()
