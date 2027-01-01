"""Validate complete blocks, pair on inputs, and publish compact tables."""
import csv
import json
from collections import Counter, defaultdict
from math import sqrt
from statistics import mean

from run import FIRST, COUNT, OUT, ROOT, BUDGET_ARMS

DOC = ROOT / "docs/balance/strategy-4"
SHIPS = "Endeavour Thunderbolt Titania Ganymede Callisto Orion".split()
TACTICS = "burn emp guard engine combo adaptive beginner".split()
ROUTES = "rush home liberate explore mixed".split()
BUDGETS = "repair invest counter reserve adaptive".split()
DIMS = dict(ship=SHIPS, tactic=TACTICS, route=ROUTES, policy=BUDGETS)
SEEDS = range(FIRST, FIRST + COUNT)


def load(arm):
    rows = {}
    for first in SEEDS[::5]:
        path = OUT / f"{arm}-{first}.jsonl"
        assert "ERROR:" not in path.with_suffix(".log").read_text(errors="replace")
        for line in path.read_text(encoding="utf-8").splitlines():
            r = json.loads(line)
            key = r["seed"], r["ship"], r["tactic"]
            assert key not in rows and r["arm"] == arm
            assert r["status"] in {"ftl", "home_lost", "loss_hull", "loss_systems",
                                   "draw_hull", "draw_systems", "round_limit", "action_limit", "ground_limit"}, r
            if win(r):
                assert r["boss"] and min(r["integrity"], r["hull"]) > 0
            assert r["salvage"] >= 0 and r["battles"] == len(r["contacts"])
            rows[key] = r
    expected = {}
    for seed in SEEDS:
        for i, tactic in enumerate(TACTICS):
            budget = BUDGETS[(seed // 5 + 2 * i) % 5]
            if arm in BUDGET_ARMS and budget != BUDGETS[BUDGET_ARMS[arm]]:
                continue
            for ship in (["Titania"] if arm in "CE" else SHIPS):
                expected[seed, ship, tactic] = ROUTES[(seed + i) % 5], budget
    assert {k: (r["route"], r["policy"]) for k, r in rows.items()} == expected
    return rows


def win(r):
    return int(r["status"] == "ftl")


def spent(r):
    return sum(r["spent"].values())


def rate(rs):
    return f"{100 * mean(map(win, rs)):.1f}"


def groups(rs):
    yield "All", rs
    for field, categories in DIMS.items():
        for label in categories:
            group = [r for r in rs if r[field] == label]
            if group:
                yield f"{field} · {label}", group


def interval(samples, paired=False):
    # Intercept-only cluster sandwich. Some budgets have 6 rows on a map, others 12.
    g = len(samples)
    n = sum(map(len, samples.values()))
    estimate = sum(map(sum, samples.values())) / n
    residuals = [sum(v) - estimate * len(v) for v in samples.values()]
    delta = estimate * 100
    half = 196 * sqrt(g / (g-1) * sum(x*x for x in residuals)) / n
    if paired:
        return f"{delta:+.1f} [{delta-half:+.1f}, {delta+half:+.1f}]"
    return f"{delta:.1f} [{max(0,delta-half):.1f}, {min(100,delta+half):.1f}]"


def table(headers, data):
    return "\n".join("| " + " | ".join(map(str, row)) + " |" for row in
                     [headers.split(), ["---"] * len(headers.split()), *data])


def matrix(rs, field, cols):
    return table("Ship " + " ".join(cols), [
        [ship] + [rate([r for r in rs if r["ship"] == ship and r[field] == c]) for c in cols]
        for ship in SHIPS])


def totals(rs, key):
    values = Counter()
    for r in rs:
        values.update(r[key])
    return values


def summary(label, rs):
    seeds = defaultdict(list)
    for r in rs:
        seeds[r["seed"]].append(win(r))
    battles = sum(r["battles"] for r in rs)
    ground = [g for r in rs for g in r["ground"]]
    return [label, len(rs), sum(map(win, rs)), interval(seeds),
            f"{100*mean(r['hull'] > 0 for r in rs):.1f}",
            *(f"{mean(r[k] for r in rs):.1f}" for k in ("hull","integrity","seconds","travel","pois")),
            f"{100*sum(r['emp'] for r in rs)/battles:.1f}",
            f"{sum(g[0]=='VICTORY' for g in ground)}/{len(ground)}" if ground else "—"]


def economics(label, rs):
    return [label, *(f"{mean(x):.1f}" for x in (
        [r["salvage"] + spent(r) for r in rs], [spent(r) for r in rs],
        [r["salvage"] for r in rs], [r["points"] for r in rs],
        [len(r["skills"]) for r in rs], [sum(r["upgrades"].values()) for r in rs],
        [r["stops"] for r in rs], [r["detour"] for r in rs]))]


def combat(label, rs):
    battles = sum(r["battles"] for r in rs)

    def per(key):
        return f"{sum(r[key] for r in rs)/battles:.1f}"

    def vector(key):
        return "/".join(f"{sum(r[key][i] for r in rs)/battles:.1f}" for i in range(3))

    return [label, battles, per("rounds"), per("shields"), vector("payments"), vector("reserves"),
            per("charge"), per("disruptions"), per("sacrifice"),
            *(f"{sum(v[i] for r in rs for v in r['cards'].values())/battles:.1f}" for i in (1,2,3))]


def cards(rs):
    result = defaultdict(lambda: [0]*6)
    for r in rs:
        for card, stats in r["cards"].items():
            for i, count in enumerate(stats):
                result[card.rstrip("+")][i] += count
        for card, count in r["upgrades"].items():
            result[card.rstrip("+")][4] += count
        for card, count in r["acquired"].items():
            result[card][5] += count
    return result


def arm_report(arm, rs):
    titania = [r for r in rs if r["ship"] == "Titania"]
    name = "Siege Doctrine 40" if arm == "A" else "Hull Doctrine 36"
    lines = [f"# {arm} · {name}", "[Study design, interpretation and limitations](README.md) · [Paired results](comparison.md)",
             "## System 1 outcomes",
             "FTL % includes an approximate 95% seed-cluster interval. Hull+ counts positive final Hull even on systems or Homeworld defeat. Time and travel are mean strategic seconds until each run stopped. EMP is a percentage of space contacts. Ground shows wins/attempts.",
             table("Group Runs FTL FTL% Hull+% Hull Home Time Travel PoIs EMP% Ground",
                   [summary(label, group) for label, group in groups(rs)]),
             "## FTL by ship and policy",
             "Each cell contains a percentage from 50 runs per tactic or 70 per route or budget.",
             *(matrix(rs, field, cols) for field, cols in list(DIMS.items())[1:]),
             "## Space combat",
             "Means per contact, including defeats. Supply vectors follow Materials/Energy/Crew. Charge and reserves are measured at battle end. Paid Hull counts explicit sacrifices. Upgraded plays are included in plays.",
             table("Group Contacts Rounds Shields Spent Reserves Charge Disruptions Paid-Hull Plays Discards Upgraded",
                   [combat(label, group) for label, group in groups(rs) if label.split()[0] in ('All','ship','tactic')]),
             "## Economy",
             "Means per expedition. Income is final balance plus recorded costs from a zero start. Outbound time includes interrupted legs toward the station. SP, purchased nodes and applied grid upgrades include end-of-system progression.",
             table("Group Income Spent Left SP Nodes Upgrades Stops Outbound",
                   [economics(label, group) for label, group in groups(rs)]),
             "### Transactions",
             "Short counts insufficient balance when that item came up in the policy order, before discretionary reserves. Uses include free finds. Hull and Shield uses count points. Inventory is summed across runs. FTL with a purchase is descriptive and subject to survival and route selection.",
             ]
    purchases = []
    uses = totals(rs,"uses")
    for item, n in totals(rs,"buys").most_common():
        buyers = [r for r in rs if item in r["buys"]]
        purchases.append([item, len(buyers), n, totals(rs,"spent")[item], totals(rs,"short")[item],
                          totals(rs,"offered")[item] or "—", uses.get(item+"_hp", uses.get(item,"—")),
                          totals(rs,"unused").get(item,"—"),rate(buyers)])
    lines += [table("Item Buyers Purchases Salvage Short Considered Used Unused FTL%",purchases),
              table("Budget " + " ".join(p[0] for p in purchases), [
                  [policy]+[totals([r for r in rs if r["policy"]==policy],"spent")[p[0]] for p in purchases]
                  for policy in BUDGETS]),
              "The second table gives total Salvage by budget and purchase category.",
              "## Threats and stopping conditions",
              table("Outcome Runs", Counter(r["status"] for r in rs).most_common())]
    ground = [g for r in rs for g in r["ground"]]
    failures = Counter("after" if r["boss"] else "at" if r["contacts"][-1][5] else "before"
                       for r in rs if not win(r))
    played = sum(any(name.rstrip("+") == card and stats[1] for name,stats in r["cards"].items())
                 for r in rs for card in r["acquired"])
    lines += [f"{sum(r['boss'] for r in rs)} mothership victories, {sum(r['boss'] and not win(r) for r in rs)} without FTL. "
              f"{sum(r['cleanup'] for r in rs)} post-collapse space contacts. "
              f"{sum(r['waves'] for r in rs)} hostile spawns, {sum(r['missiles'] for r in rs)} manual missile intercepts, "
              f"{sum(r['shots'] for r in rs)} turret missile shots, {sum(r['kills'] for r in rs)} missiles destroyed by turrets, "
              f"{uses['support']} support hits in space, {uses['decoy']} decoys deployed and {totals(rs,'unused')['decoy']} unused.",
              f"Ground averaged {mean(g[1] for g in ground):.1f} rounds, {mean(g[2] for g in ground):.2f} lanes secured and {mean(g[3] for g in ground):.2f} lost.",
              f"Non-completions by last contact relative to the mothership were {failures['before']} before, "
              f"{failures['at']} at and {failures['after']} after. Minimum observed Homeworld integrity was {min(r['integrity'] for r in rs)}.",
              f"{played} of {sum(totals(rs,'acquired').values())} Black Market and Random Arsenal cards saw a space play. "
              f"{sum(win(r) and not r['stops'] for r in rs)} FTL runs never docked. "
              f"{sum(win(r) and 'field' not in r['buys'] for r in rs)} succeeded without field repairs.",
              "## Titania cards",
              "Draw counts follow the harness refill hooks and can omit replacements. Upgrade tiers are pooled. See [all card activity](cards.csv).",
              table("Card Draws Plays Discards Upgraded-plays Grid-upgrades Market-acquisitions",
                    [[k,*v] for k,v in sorted(cards(titania).items(),key=lambda x:-x[1][1]) if v[1]>=100 or k in
                     ("Reactor Overload","Hull Reclamation","Bulkhead Reconstruction","Reactive Bastion")])]
    (DOC / f"{arm}.md").write_text("\n\n".join(lines)+"\n", encoding="utf-8")


def compare(data, first, second, keys, label):
    pairs = [(data[first][k], data[second][k]) for k in keys]
    seeds = defaultdict(list)
    for a,b in pairs:
        seeds[a["seed"]].append(win(b)-win(a))
    return [label,len(pairs),rate([a for a,b in pairs]),rate([b for a,b in pairs]),
            sum(win(b)>win(a) for a,b in pairs),sum(win(a)>win(b) for a,b in pairs),
            interval(seeds, paired=True), *(f"{mean(b[k]-a[k] for a,b in pairs):+.1f}" for k in ("hull","integrity","seconds","salvage"))]


def comparison(data):
    a = data["A"]
    for arm, rows in data.items():
        for key,r in rows.items():
            assert all(a[key][k]==r[k] for k in ("opponents","layout","route","policy"))
            if arm == "B" and key[1] != "Titania":
                assert r == dict(a[key], arm="B"), key
            if key[1] == "Titania":
                assert r["start"] == {"B":36,"E":32}.get(arm,40)
                assert r["signature"] == ("Reactor Overload" if arm in "BCE" else "Reactive Bastion")
                assert (a[key]["deck"] == r["deck"]) == (arm not in "BCE")
    titan = list(data["C"])
    head = "Contrast Pairs First% Second% Gained Lost Δpp Hull Home Seconds Salvage"
    lines = ["# Matched System 1 comparison","[Study design and recommendations](README.md) · [A](A.md) · [B](B.md)",
             "All 1,750 non-Titania A/B pairs matched on every recorded field apart from arm. The two main arms each include 350 Titania runs. C and E change only Hull relative to B. D holds portable countermeasures under A's counter budget.",
             "Gained and lost count FTL flips. Differences are second minus first. Intervals use ±1.96 seed-clustered standard errors. Small subgroups are exploratory. Terminal means include defeats.",
             table(head, [compare(data,x,y,titan,f"Titania {x} → {y}") for x,y in ["AB","AC","CB","BE","AE"]] +
                   [compare(data,x,"A",list(data[x]),label) for x,label in [
                       ("D","Hold → deploy"), ("F","Save → apply grid upgrades"),
                       ("G","Skip → buy counters"), ("H","Skip → buy plating")]]),
             "D, F, G and H use public ships. D holds portable gear, including recovered items. F banks grid upgrades on the investment budget. G skips paid turrets and pulses on the counter budget. H skips plating on the repair budget. Each is paired against the corresponding subset of A. Unspent funds can flow to later choices. These estimates include downstream route changes.",
             "## Titania A → B",
             table(head,[compare(data,"A","B",[k for k in titan if a[k][field]==v],f"{field} · {v}")
                         for field,cols in list(DIMS.items())[1:] for v in cols]),
             "## Titania state and card usage",
             table("Arm Contacts Rounds Shields Spent Reserves Charge Disruptions Paid-Hull Plays Discards Upgraded",
                   [combat(arm,[data[arm][k] for k in titan]) for arm in "ACBE"]),
             table("Arm Signature-plays Reclamation Reconstruction EMP Sacrificed-Hull Hull-loss Systems-loss Limits",
                   [identity(arm, [data[arm][k] for k in titan]) for arm in "ACBE"])]
    (DOC / "comparison.md").write_text("\n\n".join(lines)+"\n",encoding="utf-8")


def identity(arm, rs):
    stats = cards(rs)
    return [arm, *(stats[name][1] for name in (rs[0]["signature"], "Hull Reclamation","Bulkhead Reconstruction")),
            sum(r["emp"] for r in rs),sum(r["sacrifice"] for r in rs),
            *(sum(r["status"].endswith(suffix) for r in rs) for suffix in ("hull","systems","limit"))]


if __name__ == "__main__":
    DOC.mkdir(parents=True,exist_ok=True)
    data = {arm:load(arm) for arm in "ABCDEFGH"}
    comparison(data)
    with (DOC / "cards.csv").open("w", encoding="utf-8",newline="") as stream:
        writer = csv.writer(stream,lineterminator="\n")
        writer.writerow("arm card draws plays discards upgraded_plays grid_upgrades market_acquisitions".split())
        for arm in "AB":
            rows = list(data[arm].values())
            arm_report(arm, rows)
            for name,stats in sorted(cards(rows).items()):
                writer.writerow([arm,name,*stats])
    print("Validated", {arm:len(rows) for arm,rows in data.items()})
