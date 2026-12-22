#!/usr/bin/env python3
"""Balance simulator v1 (build prompt, Fairness targets and simulators): what
each tower is worth against each enemy class, measured in the sim.

Every tower gets the same credits and stands on the same test lane, played by
the reference model (an exact twin of the sim, D-028). Its value is the
strongest stream of that class it holds: the HP and shield walking in per
second, per 100 credits, while it kills at least 80% of the aliens. So range,
splash, overkill, armor, shield regen and missed shots all count, which the
build prompt's hand math can't do.

How a measurement is set up:
- The lane bends into two hairpins, like the stages' lanes, and the air route
  flies straight over it. Each tower's copies stand on the free pads that see
  the most of the route at that tower's range.
- Each class comes in the formation the stages use (packs of Swarmers and
  Skimmers, Brutes one at a time). The gap between formations shrinks until too
  many get through; the shortest gap held gives the value. A tower that can't
  stop even lone formations scores 0.
- Cloaked aliens are measured with a tower that reveals on its own pad, once
  the sim runs one. Its cost is left out: it's the same for every tower.
- A Titan's released Swarmers are left out: they would count as kills of
  another class.

A tower the sim can't run yet shows as "waiting on the sim". It's measured as
soon as sim_cases.SUPPORTED_TOWER_ABILITIES covers it; nothing here changes.

    python3 tools/balance_sim.py             # the table
    python3 tools/balance_sim.py --check     # exit 1 if a combat tower loses its best matchup
    python3 tools/balance_sim.py --json      # the numbers, for other tools

--check reads the counter chart: a tower must have the best value among the
towers measured in every class it's Strong against. A tower that's Strong
against nothing (the Pulse Turret) is checked in the classes it's Neutral
against and no tower is Strong against. It isn't in CI: balance values are the
owner's call (D-043).
"""
from __future__ import annotations

import argparse
import copy
import dataclasses
import json
import sys

import config_tool
import sim_cases
import stages
import wave_pressure
from reference import sim_model

# Test settings, not balance values. The budget buys a whole number of every
# combat tower (100, 150 and 200 credits), and the pads hold them all.
BUDGET = 1200
LANE = {
    "id": "test",
    "ground": [[500, 0], [500, 3500], [3500, 3500], [3500, 5500], [1500, 5500], [1500, 9500], [3500, 9500],
               [3500, 12500], [4500, 12500], [4500, 13500]],
    "air": [[4500, 0], [4500, 13500]],
}
PADS = [[2, 4], [2, 7], [2, 8], [2, 11], [4, 4], [4, 6], [4, 8], [4, 11], [2, 2], [5, 12], [0, 7], [3, 7], [5, 6], [5, 9]]
REVEAL_PAD = [2, 6]
# class: (aliens in a formation, ms between them)
FORMATIONS = {
    "swarm": (8, 150),
    "armored": (1, 0),
    "shielded": (2, 1000),
    "air": (5, 150),
    "cloaked": (3, 800),
    "titan": (1, 0),
}
HELD = 0.8  # the share of the stream it must kill
TICK_MS = sim_cases.MS_PER_TICK
MIN_GAP_MS = 200
LONE_GAP_MS = 60_000  # formations this far apart never meet
MIN_FORMATIONS = 12
WAITING = "waiting on the sim"


@dataclasses.dataclass
class Table:
    """value[class][tower id]: HP per second held per 100 credits, None when the
    tower can't hit the class, or WAITING. at_limit holds the (class, tower id)
    pairs that held even the densest stream tried, so are worth at least that."""
    value: dict[str, dict[str, float | str | None]]
    at_limit: set[tuple[str, str]] = dataclasses.field(default_factory=set)


def combat_towers(data: dict) -> list[str]:
    return [t["id"] for t in data["towers"]["towers"] if t["damage_x100"] > 0]


def supported(data: dict) -> set[str]:
    bundle = {"data": data}
    return {t["id"] for t in data["towers"]["towers"] if sim_cases.resolve_tower(bundle, t).supported}


def revealer(data: dict) -> str:
    """A tower the sim runs that reveals cloaked aliens, or ""."""
    return next(iter(sorted(wave_pressure.revealers(data) & supported(data))), "")


def _class_enemy(data: dict, klass: str) -> dict:
    return next(e for e in data["enemies"]["enemies"] if e["class"] == klass)


def _bench_data(data: dict) -> dict:
    """The balance data with nothing released on death."""
    out = copy.deepcopy(data)
    for e in out["enemies"]["enemies"]:
        e["abilities"] = [a for a in e["abilities"] if a["type"] != "spawn_on_death"]
    return out


def _commands(tower: dict, budget: int, air: bool, reveal: str) -> list[dict]:
    """The tower's copies on the pads that see the most of the route, best first."""
    route = LANE["air" if air else "ground"]
    seen = {tuple(p): wave_pressure._covered_length(route, [(p[0] * 1000 + 500, p[1] * 1000 + 500, tower["range_mt"])])
            for p in PADS}
    pads = sorted(PADS, key=lambda p: (-seen[tuple(p)], p))
    count = budget // tower["cost_credits"]
    if count > len(pads):
        raise ValueError(f"{count} of {tower['id']} don't fit on {len(pads)} pads")
    out = [{"tick": 0, "type": "place", "args": {"tower": tower["id"], "tile": pad}} for pad in pads[:count]]
    if reveal:
        out.append({"tick": 0, "type": "place", "args": {"tower": reveal, "tile": REVEAL_PAD}})
    return out


def share_killed(data: dict, tower_id: str, klass: str, gap_ms: int, budget: int = BUDGET, reveal: str = "") -> float:
    """The share of a stream, one formation every gap_ms, that budget credits of one tower kill."""
    bench = _bench_data(data)
    towers = {t["id"]: t for t in bench["towers"]["towers"]}
    enemy = _class_enemy(bench, klass)
    count, interval_ms = FORMATIONS[klass]
    travel_ms = stages.path_length(LANE["ground"]) * 1000 // enemy["speed_mtps"]
    # Long enough that the lane fills and stays full for as long as a crossing takes.
    formations = max(MIN_FORMATIONS, -(-2 * travel_ms // gap_ms))
    groups = [{"enemy": enemy["id"], "lane": "test", "count": count, "offset_ms": i * gap_ms, "interval_ms": interval_ms,
               "jitter_ms": 0} for i in range(formations)]
    aliens = count * formations
    spec = {
        "battle_id": f"balance_{tower_id}_{klass}", "mode": "pve", "seed": 1,
        "max_ms": formations * gap_ms + 4 * travel_ms + 60_000,
        "lives": aliens * enemy["leak_lives"] + 1,
        "credits": budget + (towers[reveal]["cost_credits"] if reveal else 0),
        "towers": sorted({tower_id, reveal} - {""}),
        "call_credits_per_s": 0, "call_credits_max": 0, "clean_wave_credits": 0,
        "map": {"lanes": [LANE], "build_tiles": [*PADS, REVEAL_PAD]},
        "waves": [{"start_ms": 0, "hp_bp": 10000, "credits_bp": 0, "groups": groups}],
        "commands": _commands(towers[tower_id], budget, enemy["movement"] == "air", reveal),
    }
    result = sim_model.run(sim_cases.case_from_spec(config_tool.make_bundle(bench), spec))
    if result.outcome != "cleared" or result.refused:
        raise RuntimeError(f"{spec['battle_id']}: {result.outcome}, {result.refused} commands refused")
    return result.kills / aliens


def shortest_gap(data: dict, tower_id: str, klass: str, reveal: str = "") -> int | None:
    """The shortest gap in ms, in whole ticks, at which the tower still holds the stream; None if it never does."""
    if share_killed(data, tower_id, klass, LONE_GAP_MS, reveal=reveal) < HELD:
        return None
    low, high = MIN_GAP_MS // TICK_MS - 1, LONE_GAP_MS // TICK_MS  # low isn't held (or is off the scale), high is
    while high - low > max(1, high // 50):  # to 2%
        middle = (low + high) // 2 if high < 4 * max(low, 1) else high // 2
        if share_killed(data, tower_id, klass, middle * TICK_MS, reveal=reveal) >= HELD:
            high = middle
        else:
            low = middle
    return high * TICK_MS


def measure(data: dict, tower_id: str, klass: str, reveal: str = "") -> tuple[float, bool]:
    """(HP and shield per second held per 100 credits, whether that's the densest stream tried)."""
    gap = shortest_gap(data, tower_id, klass, reveal)
    enemy = _class_enemy(data, klass)
    hp = FORMATIONS[klass][0] * (enemy["hp_x100"] + enemy["shield_x100"]) / 100.0
    return (0.0, False) if gap is None else (hp / (gap / 1000.0) / (BUDGET / 100.0), gap <= MIN_GAP_MS)


def can_hit(data: dict, tower_id: str, klass: str, reveal: str) -> bool:
    row = data["counters"]["counters"].get(tower_id, {}).get(klass, {"rating": "cant_hit"})
    if row["rating"] == "cant_hit":
        return False
    return klass != "cloaked" or bool(reveal) or row.get("unrevealed_damage_bp", 0) > 0


def table(data: dict) -> Table:
    out = Table({})
    runs = supported(data)
    reveal = revealer(data)
    for klass in FORMATIONS:
        row: dict[str, float | str | None] = {}
        for tid in combat_towers(data):
            if not can_hit(data, tid, klass, "any"):
                row[tid] = None
            elif tid not in runs or not can_hit(data, tid, klass, reveal):
                row[tid] = WAITING
            else:
                row[tid], limit = measure(data, tid, klass, reveal if klass == "cloaked" else "")
                if limit:
                    out.at_limit.add((klass, tid))
        out.value[klass] = row
    return out


def best_matchups(data: dict) -> dict[str, list[str]]:
    """The classes each combat tower should win, from the counter chart."""
    counters = data["counters"]["counters"]
    towers = combat_towers(data)
    strong = {tid: [c for c in FORMATIONS if counters[tid][c]["rating"] == "strong"] for tid in towers}
    claimed = {c for classes in strong.values() for c in classes}
    return {tid: strong[tid] or [c for c in FORMATIONS if counters[tid][c]["rating"] == "neutral" and c not in claimed]
            for tid in towers}


def check(data: dict, result: Table) -> list[tuple[str, str, str]]:
    """(tower, class, verdict) for each best matchup: "wins", "loses to ..." or WAITING."""
    out = []
    for tid, classes in best_matchups(data).items():
        if not classes:
            out.append((tid, "", "has no best matchup in the counter chart"))
        for klass in classes:
            row = result.value[klass]
            mine = row[tid]
            rivals = {t: v for t, v in row.items() if t != tid and isinstance(v, float)}
            best = max(rivals, key=lambda t: rivals[t], default="")
            if mine == WAITING:
                verdict = WAITING
            elif best and rivals[best] >= mine:
                verdict = f"loses to {best} ({mine:.1f} against {rivals[best]:.1f})"
            else:
                verdict = "wins"
            out.append((tid, klass, verdict))
    return out


def print_table(data: dict, result: Table) -> None:
    towers = combat_towers(data)
    print(f"HP per second held per 100 credits, measured in the sim with {BUDGET} credits of each tower")
    print(f"{'class':<10}" + "".join(f"{t:>16}" for t in towers))
    for klass, row in result.value.items():
        cells = ["can't hit" if v is None else ("waiting" if v == WAITING else (">" if (klass, t) in result.at_limit else "") + f"{v:.1f}")
                 for t, v in ((t, row[t]) for t in towers)]
        print(f"{klass:<10}" + "".join(f"{c:>16}" for c in cells))
    if result.at_limit:
        print(f"> held even the densest stream tried, a formation every {MIN_GAP_MS} ms")
    runs = supported(data)
    idle = [t["id"] for t in data["towers"]["towers"] if t["id"] not in runs]
    if idle:
        print(f"Waiting on the sim: {', '.join(idle)}")
    support = [t["id"] for t in data["towers"]["towers"] if t["damage_x100"] == 0 and t["id"] in runs]
    if support:
        print(f"No damage of its own, so not in the table: {', '.join(support)}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="exit 1 if a combat tower loses its best matchup")
    parser.add_argument("--json", action="store_true", help="print the numbers as JSON")
    args = parser.parse_args(argv)
    data = config_tool.load_balance()
    result = table(data)
    verdicts = check(data, result)
    if args.json:
        print(json.dumps({"value": result.value, "at_limit": sorted(result.at_limit),
                          "matchups": [dict(zip(("tower", "class", "verdict"), v)) for v in verdicts]}, indent=1))
    else:
        print_table(data, result)
        print("Best matchups (the counter chart):")
        for tid, klass, verdict in verdicts:
            print(f"  {tid} against {klass or 'nothing'}: {verdict}")
    failed = [v for v in verdicts if v[2] not in ("wins", WAITING)]
    if args.check:
        if not args.json:
            print("RESULT: " + ("FAIL" if failed else "PASS"))
        return 1 if failed else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
