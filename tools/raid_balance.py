#!/usr/bin/env python3
"""Raid balance simulator: how armies fare against each sample base, and what
each unit is worth, measured in the sim.

For each base it draws hundreds of armies at the base's own Nexus level. An army
is a block of one Breacher's supply and a random rest, half the time with a Breacher in the
rest, sent in random waves within the first 10 s, mostly down one lane. The same rest
and the same deployment are then played once with each unit filling the block
(leftover supply goes to Trooper Squads), so only the unit differs. From that:

- win rate: the share of raids that bring the Core down, with and without a
  Breacher anywhere in the army;
- what a unit contributes: the win rate with it in the block, minus the best win
  rate any other unit reaches in its place. Above 0, it's the best pick. It's
  measured apart for armies whose rest has a Breacher and for those without, where
  the other units are compared among themselves: what to bring if not a Breacher. The
  "only one" share is of samples that no other unit in the block wins;
- how raids go: length, towers and walls brought down, units a wall held, towers
  Ghosts turned off, and when the last of the garrison was seen;
- careless armies (tools/raid_sim.py): one unit type, sent six ways. All should lose;
- the attack plans in raids.json, and the fastest winning army found.

It plays the C++ core itself (sim/native/tests/core_check.cpp, built with g++ or
clang++), thousands of raids in well under a minute. The draws depend only on
--seed, so two configs are compared on the same armies.

    python3 tools/raid_balance.py                       # the config in config/balance
    python3 tools/raid_balance.py --raids other.json    # the same with another raids.json
    python3 tools/raid_balance.py --json                # the numbers, for other tools

It judges nothing and gates nothing: raid numbers are the owner's call.
"""
from __future__ import annotations

import argparse
import copy
import dataclasses
import json
import os
import random
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from statistics import median

import check_sim_native
import config_tool
import raid_sim
import raids
import sim_cases

FILLER = "trooper_squad"
BREACHER = "breacher_titan"
SAMPLES = 400


@dataclasses.dataclass(frozen=True)
class Played:
    """One raid, as core_check's raid_stats tells it."""
    outcome: str
    ticks: int
    core_hp_x100: int
    towers_down: int
    walls_down: int
    held: int
    disabled: int
    garrison_lost: int
    garrison_left: int
    garrison_until: int  # the last tick a garrison unit was on the field
    garrison_out: int  # the tick the last of the garrison had left the Core, 0 if it didn't
    lost: int
    left: int

    @property
    def won(self) -> bool:
        return self.outcome == "breached"


def room(units: dict[str, dict], unit: str, supply: int, taken: int) -> int:
    """How many of a unit fit in the supply and under its limit, with some already taken."""
    most = units[unit]["max_per_army"]
    return max(0, min(supply // units[unit]["supply"], most - taken if most else supply))


def fill(units: dict[str, dict], unit: str, supply: int, rest: dict[str, int]) -> dict[str, int]:
    """As many of a unit as fit beside the rest, and Trooper Squads in what's left."""
    out = {unit: room(units, unit, supply, rest.get(unit, 0))}
    supply -= out[unit] * units[unit]["supply"]
    out[FILLER] = out.get(FILLER, 0) + room(units, FILLER, supply, rest.get(FILLER, 0) + out.get(FILLER, 0))
    return {u: n for u, n in out.items() if n}


def draw_rest(rnd: random.Random, units: dict[str, dict], supply: int, breacher: bool) -> dict[str, int]:
    out = {BREACHER: 1} if breacher else {}
    supply -= units[BREACHER]["supply"] if breacher else 0
    others = sorted(u for u in units if u != BREACHER)
    while True:
        fits = [u for u in others if room(units, u, supply, out.get(u, 0))]
        if not fits:
            return out
        unit = rnd.choice(fits)
        count = rnd.randint(1, min(3, room(units, unit, supply, out.get(unit, 0))))
        out[unit] = out.get(unit, 0) + count
        supply -= count * units[unit]["supply"]


def draw_wave(rnd: random.Random, lanes: list[str], main: str) -> dict:
    return {"lane": main if rnd.random() < 0.85 else rnd.choice(lanes), "at_ms": rnd.randrange(0, 10_001, 500),
            "interval_ms": rnd.choice((0, 500, 1000))}


def armies(part: dict, base: dict, samples: int, seed: int) -> list[dict]:
    """The raids to play: {"block": the unit in it, "sample", "breacher": one in the rest, "plan"}."""
    units = {u["id"]: u for u in part["units"]}
    lanes = [lane["id"] for lane in base["lanes"]]
    block = units[BREACHER]["supply"]
    limit = raids.supply_limit(part, base["nexus_level"])
    out = []
    for i in range(samples):
        rnd = random.Random(f"aetd-raid-balance:{seed}:{base['id']}:{i}")
        breacher = i % 2 == 0
        rest = draw_rest(rnd, units, limit - block, breacher)
        main = rnd.choice(lanes)
        waves = {u: draw_wave(rnd, lanes, main) for u in rest}
        block_wave = draw_wave(rnd, lanes, main)
        for unit in units:
            if unit == BREACHER and breacher:
                continue  # one an army
            groups = [(u, n, waves[u]) for u, n in rest.items()] + [(u, n, block_wave) for u, n in fill(units, unit, block, rest).items()]
            out.append({"block": unit, "sample": i, "breacher": breacher, "plan": {
                "id": "drawn", "base": base["id"], "nexus_level": base["nexus_level"],
                "deployments": [{"unit": u, "count": n, **wave} for u, n, wave in groups]}})
    return out


def build_core() -> Path:
    return check_sim_native.build("balance O2", ["-O2"])


def play_all(core: Path, bundle: dict, plans: list[dict]) -> list[Played]:
    """Every plan on its base, on all cores."""
    part = bundle["data"]["raids"]
    bases = {b["id"]: b for b in part["bases"]}

    def lines(plan: dict) -> list[str]:
        spec = raids.build_spec(part, bases[plan["base"]], raids.plan_army(plan), 1, raids.plan_commands(plan))
        return sim_cases.driver_lines(sim_cases.case_from_spec(bundle, spec)) + ["raid_stats"]

    workers = os.cpu_count() or 1
    chunks = [plans[i::workers] for i in range(workers)]

    def run(chunk: list[dict]) -> list[Played]:
        text = "\n".join(line for plan in chunk for line in lines(plan)) + "\n"
        answer = subprocess.run([str(core)], input=text, capture_output=True, text=True, check=True).stdout.splitlines()
        if len(answer) != len(chunk) or "error" in answer:
            raise SystemExit("error: the core refused a raid this tool drew")
        return [Played(a.split()[0], *(int(v) for v in a.split()[1:])) for a in answer]

    out: list[Played | None] = [None] * len(plans)
    with ThreadPoolExecutor(workers) as pool:
        for i, played in enumerate(pool.map(run, chunks)):
            out[i::workers] = played
    return out  # type: ignore[return-value]


def without_walls(bundle: dict) -> dict:
    out = copy.deepcopy(bundle)
    for base in out["data"]["raids"]["bases"]:
        base["walls"] = []
    return out


def without_disabling(bundle: dict) -> dict:
    out = copy.deepcopy(bundle)
    for unit in out["data"]["raids"]["units"]:
        unit["abilities"] = [a for a in unit["abilities"] if a["type"] != "disable_tower"]
    return out


def rate(played: list[Played]) -> float:
    return sum(p.won for p in played) / len(played) if played else 0.0


def contributions(rows: list[tuple[dict, Played]], breacher: bool) -> dict[str, dict]:
    """Each unit's win rate in the block, that minus the best of the others', and the
    share of samples only it wins, over those whose rest does (or doesn't) have a Breacher.
    Without one, a Breacher is measured against every unit, and the others among themselves."""
    by_unit: dict[str, list[Played]] = {}
    for army, played in rows:
        if army["breacher"] == breacher:
            by_unit.setdefault(army["block"], []).append(played)
    rates = {u: rate(p) for u, p in by_unit.items()}
    winners = [[u for u, p in zip(by_unit, sample) if p.won] for sample in zip(*by_unit.values())]
    return {u: {"win": r, "contributes": r - max(v for w, v in rates.items() if w != u and (w != BREACHER or breacher)),
                "alone": sum(w == [u] for w in winners) / len(winners)} for u, r in rates.items()}


def measure(bundle: dict, core: Path, samples: int = SAMPLES, seed: int = 1) -> dict:
    part = bundle["data"]["raids"]
    out = {}
    for base in part["bases"]:
        drawn = armies(part, base, samples, seed)
        careless = raid_sim.careless_plans(part, base)
        plans = [p for p in part["attack_plans"] if p["base"] == base["id"]]
        played = play_all(core, bundle, [a["plan"] for a in drawn] + [p for _, p in careless] + plans)
        rows = list(zip(drawn, played))
        lost = played[len(drawn):len(drawn) + len(careless)]
        with_b = [p for a, p in rows if a["breacher"] or a["block"] == BREACHER]
        without = [p for a, p in rows if not a["breacher"] and a["block"] != BREACHER]
        everyone = [p for _, p in rows]
        wins = [p for p in everyone if p.won] or everyone
        ghosts = [(a, p) for a, p in rows if any(d["unit"] == "ghost_infiltrator" for d in a["plan"]["deployments"])]
        brought = sum(d["count"] for a, _ in ghosts for d in a["plan"]["deployments"] if d["unit"] == "ghost_infiltrator")
        # The same armies again with the walls gone, and the ones with Ghosts with
        # nothing turned off. Half the samples are plenty for an average.
        some = [(a, p) for a, p in rows if a["sample"] % 4 < 2]
        no_walls = play_all(core, without_walls(bundle), [a["plan"] for a, _ in some])
        some_ghosts = [(a, p) for a, p in ghosts if a["sample"] % 4 < 2]
        no_disabling = play_all(core, without_disabling(bundle), [a["plan"] for a, _ in some_ghosts])
        best = min(rows, key=lambda r: (not r[1].won, r[1].ticks))
        out[base["id"]] = {
            "win_with_breacher": rate(with_b), "win_without_breacher": rate(without),
            "units_with_breacher": contributions(rows, True), "units_without_breacher": contributions(rows, False),
            "win_length_s": [round(x / 20) for x in _spread([p.ticks for p in wins])],
            "towers_down_in_wins": median(p.towers_down for p in wins), "towers": len(base["towers"]),
            "walls_down_in_wins": median(p.walls_down for p in wins), "walls": len(base["walls"]),
            "raids_a_wall_held_someone": sum(p.held > 0 for p in everyone) / len(everyone),
            "units_held_per_raid": sum(p.held for p in everyone) / len(everyone),
            "disables_per_ghost": sum(p.disabled for _, p in ghosts) / max(1, brought),
            "walls_cost": rate(no_walls) - rate([p for _, p in some]),
            "disabling_adds": rate([p for _, p in some_ghosts]) - rate(no_disabling),
            "garrison_out_s": round(median(p.garrison_out or p.ticks for p in everyone) / 20),
            "garrison_lasts_s": round(median(p.garrison_until for p in everyone) / 20),
            "careless_wins": [what for (what, _), p in zip(careless, lost) if p.won], "careless": len(careless),
            "plans": {plan["id"]: {**dataclasses.asdict(p), "won": p.won} for plan, p in zip(plans, played[len(drawn) + len(careless):])},
            "fastest": {"s": round(best[1].ticks / 20), "won": best[1].won, "army": raids.plan_army(best[0]["plan"])["units"]},
        }
    return out


def _spread(values: list[int]) -> tuple[int, int, int]:
    """The 10th percentile, the median and the 90th."""
    values = sorted(values)
    return values[len(values) // 10], values[len(values) // 2], values[len(values) * 9 // 10]


def report(result: dict) -> None:
    for bid, r in result.items():
        low, mid, high = r["win_length_s"]
        print(f"Base {bid}")
        print(f"  win rate {r['win_with_breacher']:.0%} with a Breacher, {r['win_without_breacher']:.0%} without; "
              f"{len(r['careless_wins'])} of {r['careless']} careless armies win {r['careless_wins'][:3] or ''}")
        print(f"  a win takes {mid} s ({low} to {high}), {r['towers_down_in_wins']:g} of {r['towers']} towers and "
              f"{r['walls_down_in_wins']:g} of {r['walls']} walls down; the garrison "
              f"has all come out by {r['garrison_out_s']} s and lasts until {r['garrison_lasts_s']} s")
        print(f"  walls held someone in {r['raids_a_wall_held_someone']:.0%} of raids ({r['units_held_per_raid']:.1f} units a raid) and "
              f"cost {r['walls_cost'] * 100:.1f} points of win rate")
        print(f"  a Ghost turned off {r['disables_per_ghost']:.2f} towers, worth {r['disabling_adds'] * 100:.1f} points to armies with Ghosts")
        print("                        rest has a Breacher         no Breacher in it")
        print("  unit                  win  contrib.  only one     win  contrib.  only one")
        for unit in r["units_without_breacher"]:
            cells = []
            for group in (r["units_with_breacher"], r["units_without_breacher"]):
                cells.append(f"{group[unit]['win']:5.0%} {group[unit]['contributes'] * 100:+9.1f}{group[unit]['alone']:10.0%}" if unit in group else f"{'':24}")
            print(f"  {unit:20}{cells[0]}   {cells[1]}")
        for plan, p in r["plans"].items():
            print(f"  plan {plan}: {p['outcome']} at {p['ticks'] / 20:.0f} s, {p['lost']} units lost, {p['towers_down']} towers and "
                  f"{p['walls_down']} walls down, {p['held']} held, {p['disabled']} disabled, garrison until {p['garrison_until'] / 20:.0f} s")
        army = ", ".join(f"{e['count']} {e['unit']}" for e in r["fastest"]["army"])
        print(f"  fastest win: {r['fastest']['s']} s with {army}" if r["fastest"]["won"] else "  no army won")


def load_bundle(raids_file: Path | None) -> dict:
    data = config_tool.load_balance()
    if raids_file:
        data["raids"] = config_tool.load_json(raids_file)
    errors = config_tool.validate_balance(data)
    if errors:
        raise SystemExit("error: the config doesn't validate:\n" + "\n".join(errors))
    return config_tool.make_bundle(data)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--raids", type=Path, help="a raids.json to measure instead of config/balance/raids.json")
    parser.add_argument("--samples", type=int, default=SAMPLES, help="armies drawn a base, each played with every unit in its block")
    parser.add_argument("--seed", type=int, default=1, help="another draw of armies")
    parser.add_argument("--json", action="store_true", help="print the numbers as JSON")
    args = parser.parse_args(argv)
    result = measure(load_bundle(args.raids), build_core(), args.samples, args.seed)
    if args.json:
        print(json.dumps(result, indent=1))
    else:
        report(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
