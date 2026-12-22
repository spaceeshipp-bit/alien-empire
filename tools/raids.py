"""Raids (config/balance/raids.json): the battle spec a base and an attack plan
make, and the rules a schema can't state.

sim/core/raid.gd builds the same spec in the game; tools/gen_battles.py writes
sim/tests/generated/raid_specs.json from this module, and the GDScript tests
check raid.gd gives the same answer.
"""
from __future__ import annotations

import copy

import stages

MS_PER_TICK = 50


def supply_limit(raids: dict, nexus_level: int) -> int:
    return raids["supply"]["base"] + raids["supply"]["per_nexus_level"] * nexus_level


def tower_slots(nexus_level: int) -> int:
    """The build prompt: 10 plus 1 per 3 Nexus levels."""
    return 10 + nexus_level // 3


def plan_army(plan: dict) -> dict:
    """The army a plan needs: its units in the order it first names them."""
    counts: dict[str, int] = {}
    for d in plan["deployments"]:
        counts[d["unit"]] = counts.get(d["unit"], 0) + d["count"]
    return {"nexus_level": plan["nexus_level"], "units": [{"unit": u, "count": n} for u, n in counts.items()]}


def plan_commands(plan: dict) -> list[dict]:
    """One deploy command a unit, in tick order; units due together keep the plan's order."""
    out = []
    for d in plan["deployments"]:
        for n in range(d["count"]):
            out.append({"tick": (d["at_ms"] + n * d["interval_ms"]) // MS_PER_TICK, "type": "deploy",
                        "args": {"unit": d["unit"], "lane": d["lane"]}})
    return sorted(out, key=lambda c: c["tick"])  # stable


def build_spec(raids: dict, base: dict, army: dict, seed: int, commands: list[dict] | None = None, battle_id: str = "") -> dict:
    keys = ("core", "core_hp_x100", "lanes", "towers", "walls", "garrison")
    return {
        "battle_id": battle_id or base["id"], "mode": "raid", "seed": seed, "max_ms": raids["time_limit_ms"],
        "base": {k: copy.deepcopy(base[k]) for k in keys}, "army": copy.deepcopy(army), "commands": commands or [],
    }


def army_errors(raids: dict, army: dict, where: str) -> list[str]:
    units = {u["id"]: u for u in raids["units"]}
    errors = []
    seen: set[str] = set()
    used = 0
    for entry in army["units"]:
        unit = units.get(entry["unit"])
        if unit is None:
            errors.append(f"{where}: unknown unit {entry['unit']}")
            continue
        if entry["unit"] in seen:
            errors.append(f"{where}: lists {entry['unit']} twice")
        seen.add(entry["unit"])
        used += unit["supply"] * entry["count"]
        if unit["max_per_army"] and entry["count"] > unit["max_per_army"]:
            errors.append(f"{where}: at most {unit['max_per_army']} {entry['unit']} in an army")
    limit = supply_limit(raids, army["nexus_level"])
    if used > limit:
        errors.append(f"{where}: {used} supply is over the limit of {limit}")
    return errors


def base_errors(base: dict, towers: set[str], units: set[str], max_level: int, where: str) -> list[str]:
    """What a saved layout must keep to. The lanes stay open by the walls' own
    rule: a wall holds each unit for a while, once."""
    errors = []
    lanes = {}
    for lane in base["lanes"]:
        if lane["id"] in lanes:
            errors.append(f"{where}: lane {lane['id']} is listed twice")
        lanes[lane["id"]] = lane
    tiles = [tuple(t["tile"]) for t in base["towers"]]
    if len(tiles) != len(set(tiles)):
        errors.append(f"{where}: two towers on one tile")
    for t in base["towers"]:
        if t["tower"] not in towers:
            errors.append(f"{where}: unknown tower {t['tower']}")
        if t["level"] > max_level:
            errors.append(f"{where}: {t['tower']} is past level {max_level}")
    spots = [(w["lane"], w["at_mt"]) for w in base["walls"]]
    if len(spots) != len(set(spots)):
        errors.append(f"{where}: two walls in one place")
    for lane, at in spots:
        if lane not in lanes or not 0 < at < stages.path_length(lanes[lane]["ground"]):
            errors.append(f"{where}: a wall at {at} isn't on lane {lane}")
    for g in base["garrison"]:
        if g["unit"] not in units:
            errors.append(f"{where}: unknown unit {g['unit']}")
    return errors


def check_raids(raids: dict, enemies: dict[str, dict], towers: set[str], max_level: int) -> list[str]:
    errors: list[str] = []
    units = {u["id"] for u in raids["units"]}
    for kind in ("units", "bases", "attack_plans"):
        ids = [item["id"] for item in raids[kind]]
        if len(ids) != len(set(ids)):
            errors.append(f"raids: a duplicate id in {kind}")
    for u in raids["units"]:
        if u["alien"] not in enemies:
            errors.append(f"raids: {u['id']} is based on unknown alien {u['alien']}")
        types = [a["type"] for a in u["abilities"]]
        if len(types) != len(set(types)):
            errors.append(f"raids: {u['id']} lists an ability twice")
    if set(raids["towers"]["hp_x100"]) != towers:
        errors.append("raids: towers.hp_x100 must name every tower, and only those")
    bases = {b["id"]: b for b in raids["bases"]}
    for base in raids["bases"]:
        where = f"raids: base {base['id']}"
        errors += base_errors(base, towers, units, max_level, where)
        if len(base["towers"]) > tower_slots(base["nexus_level"]):
            errors.append(f"{where}: more than {tower_slots(base['nexus_level'])} towers at Nexus {base['nexus_level']}")
        core = [c * stages.TILE_MT + stages.TILE_MT // 2 for c in base["core"]]
        on_lane: set[tuple[int, int]] = set()
        for lane in base["lanes"]:
            on_lane |= stages.tiles_on_path(lane["ground"])
            for route in ("ground", "air"):
                x, y = lane[route][-1]
                if (x - core[0]) ** 2 + (y - core[1]) ** 2 > (3 * stages.TILE_MT // 2) ** 2:
                    errors.append(f"{where}: lane {lane['id']} {route} route doesn't end at the Core")
        for t in base["towers"]:
            c, r = t["tile"]
            if (c, r) in on_lane or [c, r] == base["core"] or c >= base["width"] or r >= base["height"]:
                errors.append(f"{where}: {t['tower']} at {t['tile']} is on a lane, on the Core or off the map")
    for plan in raids["attack_plans"]:
        where = f"raids: plan {plan['id']}"
        errors += army_errors(raids, plan_army(plan), where)
        base = bases.get(plan["base"])
        if base is None:
            errors.append(f"{where}: unknown base {plan['base']}")
            continue
        lanes = {lane["id"] for lane in base["lanes"]}
        for d in plan["deployments"]:
            if d["lane"] not in lanes:
                errors.append(f"{where}: unknown lane {d['lane']}")
            if d["at_ms"] + (d["count"] - 1) * d["interval_ms"] >= raids["time_limit_ms"]:
                errors.append(f"{where}: deploys {d['unit']} after the raid ends")
    return errors
