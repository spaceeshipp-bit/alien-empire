"""Rules for config/balance/empire.json that its schema can't express: links to
units, towers and stages in other files, and numbers that must agree."""
from __future__ import annotations

from typing import Any


def _twice(items: list[dict], label: str) -> list[str]:
    ids = [item["id"] for item in items]
    return [f"empire: {label} {i} is listed twice" for i in sorted({i for i in ids if ids.count(i) > 1})]


def check_empire(part: dict[str, Any], raids: dict[str, Any], towers: set[str], counters: dict[str, Any], stages: set[str]) -> list[str]:
    errors: list[str] = []
    buildings = {b["id"]: b for b in part["buildings"]}
    commanders = part["commanders"]["list"]
    temperaments = part["rivals"]["temperaments"]
    for items, label in ((part["buildings"], "building"), (part["units"], "unit"), (part["boosts"], "boost"), (commanders, "commander"), (temperaments, "temperament")):
        errors += _twice(items, label)

    if {u["id"] for u in part["units"]} != {u["id"] for u in raids["units"]}:
        errors.append("empire: units must be exactly the units in raids.json, which has their class and supply")
    for unit in part["units"]:
        building = unit["building"]
        if building not in buildings:
            errors.append(f"empire: {unit['id']} trains in unknown building {building}")
        if unit["building_level"] > part["max_level"]:
            errors.append(f"empire: {unit['id']} needs a building level above max_level")
        if not any(unit["cost"].values()):
            errors.append(f"empire: {unit['id']} costs nothing")

    # empire.gd looks these up by name.
    needed = {"command_nexus", "alloy_extractor", "fusion_reactor", "warehouse", "barracks", "watchtower", "hospital", "rift_gate", "vehicle_factory", "relay_hall",
              "airfield", "resonance_chamber", "research_lab"}
    if needed - set(buildings):
        errors.append(f"empire: missing buildings {sorted(needed - set(buildings))}")
    for building in part["buildings"]:
        if building["unlock_nexus"] > part["max_level"] or building["unlock_nexus"] < 1:
            errors.append(f"empire: {building['id']} unlocks at a Nexus level that doesn't exist")
        if building["build_s"] < 1 or building["max_count"] < 1:
            errors.append(f"empire: {building['id']} needs a build time and a max_count of at least 1")
    if sum(b["max_count"] for b in part["buildings"]) > part["slots"]:
        errors.append("empire: slots can't hold every building")

    for commander in commanders:
        if commander["ability"] not in part["commanders"]["abilities"]:
            errors.append(f"empire: {commander['id']} has unknown ability {commander['ability']}")
        if (commander["passive"]["kind"] in ("troops", "siege")) != ("class" in commander["passive"]):
            errors.append(f"empire: {commander['id']} needs a class exactly if its passive is for one kind of troops")

    nodes = [n["id"] for n in part["lab"]["nodes"]]
    if set(nodes) != {"light_weapons", "tech_weapons", "heavy_weapons", "garrison", "towers", "walls", "carry", "march_speed", "field_care", "production", "build_speed", "storage"} or len(nodes) != 12:
        errors.append("empire: the lab's nodes must be the twelve that lab.gd and empire.gd look up")
    armed = [u for w in part["lab"]["weapons"] for u in w["units"]]
    if sorted(armed) != sorted(u["id"] for u in part["units"]) or not {w["id"] for w in part["lab"]["weapons"]} <= set(nodes):
        errors.append("empire: every unit needs exactly one weapons node")

    steps = part["lab"]["bp_by_level"]
    if len(steps) != part["lab"]["levels"] or steps != sorted(steps, reverse=True) or sum(steps) > 1000:
        errors.append("empire: lab.bp_by_level needs one entry a level, never rising, 10% in all at most")
    veterans, honors = part["veterans"], part["honors"]
    if 10000 + veterans["ranks"] * veterans["bp_per_rank"] > part["fairness"]["marathon_strength_bp"]:
        errors.append("empire: veteran ranks add more than fairness.marathon_strength_bp allows")
    if veterans["season_keeps_bp"] > 10000:
        errors.append("empire: a season can't leave more rank than there was")
    if len(honors["day_pays_bp"]) != len(honors["day_steps"]) + 1 or honors["day_steps"] != sorted(set(honors["day_steps"])) or honors["day_pays_bp"] != sorted(honors["day_pays_bp"], reverse=True):
        errors.append("empire: honors.day_pays_bp needs one more entry than day_steps, and must never rise")

    start = part["start"]
    for building in sorted(set(start["buildings"])):
        if building not in buildings:
            errors.append(f"empire: starts with unknown building {building}")
        elif start["buildings"].count(building) > buildings[building]["max_count"] or buildings[building]["unlock_nexus"] > 1:
            errors.append(f"empire: can't start with that many {building}")
    if "command_nexus" not in start["buildings"]:
        errors.append("empire: a new game needs its command_nexus")
    for unit in start["units"]:
        if unit not in {u["id"] for u in part["units"]}:
            errors.append(f"empire: starts with unknown unit {unit}")
    for resource in ("alloy", "energy"):
        if start["resources"][resource] > part["economy"]["storage"]:
            errors.append(f"empire: starts with more {resource} than the first Warehouse holds")

    defense = part["base_defense"]
    if len(defense["order"]) != len(set(defense["order"])):
        errors.append("empire: base_defense.order lists a tower twice")
    if set(defense["order"]) != set(defense["tower_attack_x100"]):
        errors.append("empire: base_defense.order and tower_attack_x100 must have the same towers")
    for tower in sorted(set(defense["order"])):
        if tower not in towers or tower not in counters:
            errors.append(f"empire: base_defense uses {tower}, which isn't a tower that attacks")

    breach = part["fight"]["breach"]
    for key in ("damage_bp", "loot_bp", "integrity"):
        if not breach["partial"][key] <= breach["major"][key] <= breach["total"][key]:
            errors.append(f"empire: breach {key} must grow from partial to major to total")
    if breach["total"]["loot_bp"] > 10000:
        errors.append("empire: a Total breach can't loot more than everything")
    share = part["fight"]["defender_wounded_bp"]
    if not share["min"] <= share["even"] <= share["max"] <= 10000:
        errors.append("empire: defender_wounded_bp must run min <= even <= max <= 10000")

    for low, high, where in ((part["march"]["min_s"], part["march"]["max_s"], "march"), (part["gather"]["min_s"], part["gather"]["max_s"], "gather")):
        if low > high:
            errors.append(f"empire: {where}.min_s is above max_s")
    if part["rivals"]["think_min_s"] >= part["rivals"]["think_max_s"]:
        errors.append("empire: rivals.think_min_s must be below think_max_s")

    world = part["map"]
    size = min(world["width"], world["height"])
    if world["land_radius"] * 2 > size:
        errors.append("empire: map.land_radius reaches past the edge of the map")
    canyons = world["canyons"]
    for i, canyon in enumerate(canyons):
        if len(set(canyon["bridges"])) != len(canyon["bridges"]) or not all(0 <= b < 12 for b in canyon["bridges"]):
            errors.append(f"empire: canyon {i + 1} needs different bridges from 0 to 11")
    outer = canyons[0]
    for i, canyon in enumerate(canyons[1:], 2):
        gap = ((canyon["x"] - outer["x"]) ** 2 + (canyon["y"] - outer["y"]) ** 2) ** 0.5
        if gap + canyon["radius"] * 1.036 + 4 > outer["radius"]:
            errors.append(f"empire: canyon {i} must lie inside the first one with room to walk between")
    if outer["radius"] * 1.036 + 4 > world["land_radius"]:
        errors.append("empire: the first canyon leaves no outer land")
    if {c["id"] for c in world["citadels"]} != {"war_voice", "ward_voice"}:
        errors.append("empire: citadels must be war_voice and ward_voice")

    if {b["id"] for b in part["boosts"]} != {"war_note", "ward_note"}:
        errors.append("empire: boosts must be war_note and ward_note")
    if {t["id"] for t in temperaments} != {"raider", "even", "turtle", "vengeful", "wildcard"}:
        errors.append("empire: temperaments must be raider, even, turtle, vengeful and wildcard")
    for row in temperaments:
        if row["attack_player"] + row["attack_others"] + row["gather"] > 100:
            errors.append(f"empire: {row['id']} does more than 100% of the time")
    if not any(row["weight"] for row in temperaments):
        errors.append("empire: every temperament has weight 0")

    for commander in commanders:
        for tower in commander["passive"]["towers"]:
            if tower not in towers:
                errors.append(f"empire: commander {commander['id']} boosts unknown tower {tower}")
        most = 1600 if commander["passive"]["kind"] in ("speed", "gather", "loot") else 1400  # those can't win a fight (docs/HEROES.md)
        if commander["passive"]["max_bp"] > most:
            errors.append(f"empire: commander {commander['id']} passes the {most // 100}% limit on its passive")
    for stage in [*part["rift"]["stages"], part["rift"]["boss_stage"]]:
        if stage not in stages:
            errors.append(f"empire: the Rift uses unknown stage {stage}")
    return errors
