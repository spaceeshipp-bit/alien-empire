#!/usr/bin/env python3
"""Raid balance: can a sensible army beat each sample base, and does a careless one lose?

Plays raids through the reference model (tools/reference/raid_model.py).
- Each attack plan in config/balance/raids.json is a sensible army: it must win.
- A careless army is all one unit type, as many as its supply holds (one
  Breacher is all it may bring), at the base's own Nexus level. It's sent six
  ways: down the first lane or spread over every lane, all at once, one a
  second, or one every three seconds. Every one must lose.

    python3 tools/raid_sim.py            # report every base
    python3 tools/raid_sim.py --check    # exit 1 if a plan loses or a careless army wins
"""
from __future__ import annotations

import argparse
import sys
from concurrent.futures import ProcessPoolExecutor

import config_tool
import raids
import sim_cases
from reference import sim_model

PACES_MS = {"at once": 0, "one a second": 1000, "one every 3 s": 3000}


def careless_plans(part: dict, base: dict) -> list[tuple[str, dict]]:
    """(what it is, plan) for every single-type army and every way it's sent."""
    out = []
    lanes = [lane["id"] for lane in base["lanes"]]
    for unit in part["units"]:
        count = raids.supply_limit(part, base["nexus_level"]) // unit["supply"]
        if unit["max_per_army"]:
            count = min(count, unit["max_per_army"])
        for where, used in (("one lane", lanes[:1]), ("every lane", lanes)):
            for pace, ms in PACES_MS.items():
                out.append((f"{count} {unit['id']}, {where}, {pace}", {
                    "id": "careless", "base": base["id"], "nexus_level": base["nexus_level"],
                    "deployments": [{"unit": unit["id"], "count": 1, "lane": used[i % len(used)], "at_ms": i * ms,
                                     "interval_ms": 0} for i in range(count)]}))
    return out


def play(bundle: dict, plan: dict) -> sim_model.Result:
    part = bundle["data"]["raids"]
    base = next(b for b in part["bases"] if b["id"] == plan["base"])
    spec = raids.build_spec(part, base, raids.plan_army(plan), 1, raids.plan_commands(plan))
    return sim_model.run(sim_cases.case_from_spec(bundle, spec))


def _play(job: tuple[dict, dict]) -> sim_model.Result:
    return play(*job)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="exit 1 if a plan loses or a careless army wins")
    args = parser.parse_args(argv)
    bundle = config_tool.make_bundle(config_tool.load_balance())
    part = bundle["data"]["raids"]
    ok = True
    with ProcessPoolExecutor() as pool:
        for base in part["bases"]:
            plans = [p for p in part["attack_plans"] if p["base"] == base["id"]]
            careless = careless_plans(part, base)
            results = list(pool.map(_play, [(bundle, p) for p in [*plans, *(p for _, p in careless)]], chunksize=4))
            print(f"Base {base['id']}, Nexus {base['nexus_level']}: {len(base['towers'])} towers, {len(base['walls'])} walls, "
                  f"a garrison of {sum(g['count'] for g in base['garrison'])}")
            if not plans:
                print("  << no attack plan")
                ok = False
            for plan, r in zip(plans, results):
                won = r.outcome == "breached"
                ok = ok and won
                print(f"  {plan['id']}: {r.outcome} at {r.ticks / 20:.0f} s, {r.kills} of {r.spawned} units and {r.towers_down} towers lost"
                      + ("" if won else "  << a plan should win"))
            losses = results[len(plans):]
            for (what, _), r in zip(careless, losses):
                if r.outcome == "breached":
                    print(f"  << {what} won at {r.ticks / 20:.0f} s; a careless army should lose")
                    ok = False
            closest = min(zip(losses, careless), key=lambda x: x[0].core_hp_x100)
            print(f"  {sum(r.outcome != 'breached' for r in losses)} of {len(losses)} careless armies lost; the closest, "
                  f"{closest[1][0]}, left the Core {closest[0].core_hp_x100 * 100 // base['core_hp_x100']}% of its HP")
    print("RESULT: " + ("PASS" if ok else "FAIL"))
    return 0 if ok or not args.check else 1


if __name__ == "__main__":
    sys.exit(main())
