#!/usr/bin/env python3
"""Balance of the empire game: the fight, measured (docs/BALANCE.md has the findings).

    python3 tools/empire_balance.py fight      # units, the game of armies, scouting, exploits
    python3 tools/empire_balance.py agree      # the model against the real GDScript (needs godot)
    python3 tools/empire_balance.py fight --json

The fight has no dice, so a result is exact for the armies tried; what is uncertain is which
armies were tried. Armies are every split of a supply budget over the units in steps (--steps,
default quarters), with and without the one Breacher. The economy, the population and the Rift
are in tools/empire_balance_world.py.
"""
from __future__ import annotations

import argparse
import itertools
import json
import random
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import empire_balance_model as model
from empire_balance_model import FULL, Rules

REPO = Path(__file__).resolve().parents[1]
LEVELS = (2, 5, 9, 15)  # Nexus levels the rules agent asked for


# --- the model against the game ------------------------------------------------

def random_cases(rules: Rules, count: int, seed: int) -> list[dict[str, Any]]:
    rng = random.Random(seed)
    units = rules.unit_ids
    towers = list(rules.c["base_defense"]["order"])
    cases = []
    for _ in range(count):
        def side() -> list[list[Any]]:
            picked = rng.sample(units, rng.randint(1, 4))
            return [[u, 1 if rules.units[u]["max_per_army"] == 1 else rng.choice([1, 2, 3, 7, 12, 30, 80]), rng.choice([FULL, 10500, 11500, 13500, 16000]), rng.choice([FULL, 10500, 12500]), rng.choice([1, 1, 4, 9, 15])] for u in picked]
        order = towers[:]
        rng.shuffle(order)
        cases.append({"attackers": side(), "defenders": side() if rng.random() < 0.85 else [], "level": rng.choice([0, 1, 2, 3, 5, 7, 9, 12, 15]),
                      "towers": order, "stand_bp": rng.choice([FULL, 10500, 11500, 14375])})
    return [c for c in cases if c["level"] > 0 or c["defenders"]]


def model_answers(rules: Rules, cases: list[dict[str, Any]], levels: int) -> dict[str, Any]:
    fights = []
    for case in cases:
        attackers = [rules.unit_stack(*row) for row in case["attackers"]]
        defenders = [rules.unit_stack(*row) for row in case["defenders"]]
        if case["level"] > 0:
            defenders += rules.tower_stacks(case["level"], rules.towers_of(case["level"], case["towers"]), case["stand_bp"])
        strengths = [model.strength(attackers), model.strength(defenders)]
        result = model.resolve(rules.fight, attackers, defenders)
        fights.append({"breach": result["breach"], "base_damage_bp": result["base_damage_bp"], "rounds": result["rounds"], "strength": strengths,
                       "stacks": [[s["id"], s["left"], s["hp"], s["dealt"]] for s in attackers + defenders]})
    economy = []
    for level in range(1, levels + 1):
        economy.append({"level": level, "cost": {k: rules.building_cost(k, level) for k in rules.buildings}, "seconds": {k: rules.building_s(k, level) for k in rules.buildings},
                        "supply_limit": rules.supply_limit(level), "alloy": rules.per_hour("alloy", level), "energy": rules.per_hour("energy", level),
                        "storage": rules.storage("alloy", level, level), "secured": rules.secured(level), "carry": rules.carry_of({"trooper_squad": 7, "bulwark_mech": 3}, level),
                        "towers": rules.towers_of(level), "pool": rules.pool(level * 900), "units_cost": rules.cost_of_army({u: 1 for u in rules.unit_ids}, level)})
    return {"fights": fights, "economy": economy}


def game_answers(cases: list[dict[str, Any]], levels: int, godot: str = "godot") -> dict[str, Any]:
    with tempfile.TemporaryDirectory() as folder:
        asked, answered = Path(folder) / "cases.json", Path(folder) / "out.json"
        asked.write_text(json.dumps({"fights": cases, "levels": levels}), encoding="utf-8")
        subprocess.run([godot, "--headless", "--path", str(REPO / "client"), "-s", str(REPO / "tools" / "empire_balance_cases.gd"), "--", str(asked), str(answered)],
                       check=False, capture_output=True, timeout=300)
        return _ints(json.loads(answered.read_text(encoding="utf-8")))


def agree(count: int = 400, seed: int = 1, godot: str = "godot") -> list[str]:
    """Differences between this model and the game on random fights and on every economy curve. Empty means they agree."""
    rules = Rules()
    cases = random_cases(rules, count, seed)
    levels = rules.c["max_level"]
    mine, theirs = json.loads(json.dumps(model_answers(rules, cases, levels))), game_answers(cases, levels, godot)
    out = []
    for i, (a, b) in enumerate(zip(mine["fights"], theirs["fights"])):
        if a != b:
            out.append(f"fight {i}: model {a} game {b} case {cases[i]}")
    for a, b in zip(mine["economy"], theirs["economy"]):
        if a != b:
            out.append(f"economy at level {a['level']}: model {a} game {b}")
    if len(theirs["fights"]) != len(cases):
        out.append(f"the game answered {len(theirs['fights'])} of {len(cases)} fights")
    return out


def _ints(value: Any) -> Any:
    if isinstance(value, float):
        return int(value)
    if isinstance(value, dict):
        return {k: _ints(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_ints(v) for v in value]
    return value


# --- armies of one size ----------------------------------------------------------

def armies(rules: Rules, supply: int, units: list[str], steps: int = 4, titan: bool = True) -> list[dict[str, int]]:
    """Every split of `supply` over `units` in `steps` equal parts, and each again with the one Breacher.
    What a part can't fill goes to another unit of the same army, so armies use the same supply to within one unit."""
    plain = [u for u in units if rules.units[u]["max_per_army"] == 0]
    siege = [u for u in units if rules.units[u]["max_per_army"] == 1]
    out, seen = [], set()
    for with_siege in ([False, True] if titan and siege else [False]):
        room = supply - (rules.units[siege[0]]["supply"] if with_siege else 0)
        if room < 0:
            continue
        for parts in itertools.product(range(steps + 1), repeat=len(plain)):
            if sum(parts) != steps:
                continue
            army, used = {}, 0
            for unit, part in zip(plain, parts):
                n = room * part // steps // rules.units[unit]["supply"]
                if n:
                    army[unit] = n
                    used += n * rules.units[unit]["supply"]
            for unit in sorted((u for u, part in zip(plain, parts) if part > 0), key=lambda u: -rules.units[u]["supply"]):
                extra = (room - used) // rules.units[unit]["supply"]
                if extra:
                    army[unit] = army.get(unit, 0) + extra
                    used += extra * rules.units[unit]["supply"]
            if with_siege:
                army[siege[0]] = 1
            key = tuple(sorted(army.items()))
            if army and key not in seen:
                seen.add(key)
                out.append(army)
    return out


def name(army: dict[str, int]) -> str:
    short = {"trooper_squad": "Tr", "ghost_infiltrator": "Gh", "aegis_walker": "Ae", "bulwark_mech": "Bu", "hornet_gunship": "Ho", "breacher_titan": "Br"}
    return " ".join(f"{n}{short.get(u, u)}" for u, n in army.items())


def solve(payoff: list[list[float]], rounds: int = 4000) -> tuple[list[float], list[float], float, float]:
    """A zero-sum game by fictitious play: (row mix, column mix, value to the row player, gap).
    The gap is how much either side could still gain by leaving its mix; 0 is an exact answer."""
    n, m = len(payoff), len(payoff[0])
    row_count, col_count = [0] * n, [0] * m
    row_sum, col_sum = [0.0] * m, [0.0] * n  # what each column has cost, what each row has earned
    columns = [[payoff[k][j] for k in range(n)] for j in range(m)]
    i = j = 0
    for _ in range(rounds):
        row_count[i] += 1
        col_count[j] += 1
        row_sum = [a + b for a, b in zip(row_sum, payoff[i])]
        col_sum = [a + b for a, b in zip(col_sum, columns[j])]
        i = max(range(n), key=col_sum.__getitem__)
        j = min(range(m), key=row_sum.__getitem__)
    rows, cols = [c / rounds for c in row_count], [c / rounds for c in col_count]
    best_row = max(sum(payoff[a][b] * cols[b] for b in range(m)) for a in range(n))
    best_col = min(sum(payoff[a][b] * rows[a] for a in range(n)) for b in range(m))
    return rows, cols, (best_row + best_col) / 2, best_row - best_col


def top(mix: list[float], names: list[str], floor: float = 0.04) -> list[tuple[str, float]]:
    return sorted(((names[i], round(p, 3)) for i, p in enumerate(mix) if p >= floor), key=lambda pair: -pair[1])


def unit_shares(rules: Rules, mix: list[float], pool: list[dict[str, int]]) -> dict[str, float]:
    """The share of supply each unit has in a mixed strategy."""
    out = {u: 0.0 for u in rules.unit_ids}
    for p, army in zip(mix, pool):
        total = rules.supply_of(army)
        for unit, n in army.items():
            out[unit] += p * n * rules.units[unit]["supply"] / total
    return {u: round(v, 3) for u, v in out.items()}


# --- the measurements ------------------------------------------------------------

def unit_table(rules: Rules) -> list[dict[str, Any]]:
    out = []
    for unit_id, unit in rules.units.items():
        supply, cost = unit["supply"], sum(unit["cost"].values())
        out.append({"unit": unit_id, "class": unit["class"], "supply": supply, "cost": cost, "cost_per_supply": round(cost / supply, 2),
                    "hp_per_supply": round(unit["hp_x100"] / 100 / supply, 1), "attack_per_supply": round(unit["attack_x100"] / 100 / supply, 2),
                    "power_per_supply": round((unit["hp_x100"] * unit["attack_x100"]) ** 0.5 / 100 / supply, 2),
                    "power_per_cost": round((unit["hp_x100"] * unit["attack_x100"]) ** 0.5 / cost, 2), "threat": unit["threat_bp"] / FULL,
                    "train_s_per_supply": round(unit["train_s"] / supply, 1), "load_per_supply": round(unit["load"] / supply, 1)})
    return out


def field_outcome(rules: Rules, a: dict[str, int], b: dict[str, int]) -> float:
    """Open ground, a attacks b: the share of b's cost destroyed minus the share of a's."""
    r = rules.battle(a, 1, b, 1, base=False)
    return rules.cost_of_army(r["their_fallen"]) / rules.cost_of_army(b) - rules.cost_of_army(r["fallen"]) / rules.cost_of_army(a)


def field_game(rules: Rules, level: int, steps: int) -> dict[str, Any]:
    """Two armies of the same supply meet on open ground (a camp, a deposit). Both sides pick from the same armies."""
    pool = armies(rules, rules.supply_limit(level), rules.unlocked_units(level), steps)
    names = [name(a) for a in pool]
    payoff = [[field_outcome(rules, a, b) for b in pool] for a in pool]
    rows, cols, value, gap = solve(payoff)
    size = len(pool)
    beats_all = [names[i] for i in range(size) if all(payoff[i][j] > 0 for j in range(size) if j != i)]
    beaten = sum(1 for i in range(size) if all(payoff[i][j] <= 0 for j in range(size)))
    close = sum(1 for i in range(size) for j in range(size) if abs(payoff[i][j]) < 0.25) / size ** 2
    pure = {}
    for unit in rules.unlocked_units(level):
        for i, army in enumerate(pool):
            if list(army) == [unit]:
                pure[unit] = round(sum(payoff[i][j] * cols[j] for j in range(size)), 3)
    return {"level": level, "supply": rules.supply_limit(level), "armies": size, "fights": size ** 2, "attacker_mix": top(rows, names), "defender_mix": top(cols, names),
            "attacker_units": unit_shares(rules, rows, pool), "defender_units": unit_shares(rules, cols, pool), "value": round(value, 4), "gap": round(gap, 4),
            "armies_that_beat_every_other": beats_all, "armies_that_never_win": beaten, "close_fights_share": round(close, 3), "one_unit_armies_against_the_mix": pure}


def raid_value(rules: Rules, r: dict[str, Any], level: int, their_level: int, open_stock: int) -> tuple[int, int, int]:
    """(loot, cost to be whole again, loot minus cost) of one attack on a base holding `open_stock` unsecured."""
    loot = 0
    if r["won"]:
        loot = min(rules.carry_of(r["survivors"], level) * rules.carry_cut_bp(level, their_level) // FULL, open_stock * rules.loot_share_bp(level, their_level, r["breach"]) // FULL)
    cost = rules.loss_cost(r["fallen"], r["wounded"], level)
    return loot, cost, loot - cost


def typical_open_stock(rules: Rules, level: int) -> int:
    """What a rival of this level has unsecured on average when it settles (rivals.gd's settle_in): provisional, like the rival itself."""
    return sum(rules.per_hour(res, level) * 3 * 13 // 2 for res in ("alloy", "energy"))


def rival_bases(rules: Rules, level: int) -> list[tuple[dict[str, int], list[str]]]:
    """Every garrison a rival can have (two favorites and a third: 50, 30, 20) with every set of towers it can have."""
    plain = [u for u in rules.unit_ids if rules.units[u]["max_per_army"] == 0 and not rules.units[u].get("retired")]
    count = sum(rules.towers_of(level).values())
    order = rules.c["base_defense"]["order"]
    tower_sets = sorted({tuple(sorted(p[:count])) for p in itertools.permutations(order)}) if count < len(order) else [tuple(order)]
    out = []
    for first, second, third in itertools.permutations(plain, 3):
        for towers in tower_sets:
            out.append((rules.rival_garrison(level, {first: 50, second: 30, third: 20}), list(towers) + [t for t in order if t not in towers]))
    return out


def scouting(rules: Rules, level: int, steps: int, gap_levels: int = 0, sample: int = 240, seed: int = 1) -> dict[str, Any]:
    """Attacking rivals `gap_levels` above: one army picked blind for all of them, against the best army for each
    after a scout report. Payoff is loot minus the cost of being whole again."""
    their = min(level + gap_levels, rules.c["max_level"])
    pool = armies(rules, rules.supply_limit(level), rules.unlocked_units(level), steps)
    bases = rival_bases(rules, their)
    if len(bases) > sample:
        bases = random.Random(seed).sample(bases, sample)
    stock = typical_open_stock(rules, their)
    net = [[0] * len(bases) for _ in pool]
    won = [[0] * len(bases) for _ in pool]
    for i, army in enumerate(pool):
        for j, (garrison, towers) in enumerate(bases):
            r = rules.battle(army, level, garrison, their, towers=towers)
            net[i][j] = raid_value(rules, r, level, their, stock)[2]
            won[i][j] = 1 if r["won"] else 0
    n = len(bases)
    blind = max(range(len(pool)), key=lambda i: sum(net[i]))
    best = [max(range(len(pool)), key=lambda i: net[i][j]) for j in range(n)]
    scouted_net = sum(max(net[best[j]][j], 0) for j in range(n)) / n  # a scout also says when to stay home
    blind_net = sum(net[blind]) / n
    typical = sorted(sum(row) / n for row in net)
    return {"level": level, "their_level": their, "armies": len(pool), "bases": n, "fights": len(pool) * n, "open_stock": stock,
            "blind_army": name(pool[blind]), "blind_net": round(blind_net), "blind_wins": round(sum(won[blind]) / n, 3),
            "scouted_net": round(scouted_net), "scouted_wins": round(sum(won[best[j]][j] for j in range(n)) / n, 3),
            "careless_net": round(typical[len(typical) // 2]), "worst_net": round(typical[0]),
            "bases_some_army_breaches": round(sum(1 for j in range(n) if any(won[i][j] for i in range(len(pool)))) / n, 3),
            "best_armies_used": len(set(best)), "scout_cost": rules.c["march"]["scout_energy"],
            "scouting_gain": round(scouted_net - blind_net), "most_common_best": _most_common([name(pool[b]) for b in best])}


def _most_common(items: list[str], count: int = 3) -> list[tuple[str, float]]:
    tally: dict[str, int] = {}
    for item in items:
        tally[item] = tally.get(item, 0) + 1
    return [(k, round(v / len(items), 3)) for k, v in sorted(tally.items(), key=lambda pair: -pair[1])[:count]]


def base_game(rules: Rules, level: int, steps: int) -> dict[str, Any]:
    """An attacker with a full march against a defender who keeps a garrison of the same supply behind this
    level's towers and walls, each picking a mix. Payoff: 1 for a breach, else 0."""
    units = rules.unlocked_units(level)
    attack_pool = armies(rules, rules.supply_limit(level), units, steps)
    defend_pool = armies(rules, rules.supply_limit(level), units, steps, titan=False)
    payoff = [[1.0 if rules.battle(a, level, d, level)["won"] else 0.0 for d in defend_pool] for a in attack_pool]
    rows, cols, value, gap = solve(payoff)
    a_names, d_names = [name(a) for a in attack_pool], [name(d) for d in defend_pool]
    always = [a_names[i] for i in range(len(attack_pool)) if all(payoff[i])]
    walls = [d_names[j] for j in range(len(defend_pool)) if not any(payoff[i][j] for i in range(len(attack_pool)))]
    return {"level": level, "supply": rules.supply_limit(level), "fights": len(attack_pool) * len(defend_pool), "attacker_mix": top(rows, a_names), "defender_mix": top(cols, d_names),
            "attacker_units": unit_shares(rules, rows, attack_pool), "defender_units": unit_shares(rules, cols, defend_pool), "breach_rate": round(value, 3), "gap": round(gap, 3),
            "share_of_all_pairs_breached": round(sum(map(sum, payoff)) / len(attack_pool) / len(defend_pool), 3),
            "attacks_that_always_breach": always[:6], "attacks_that_always_breach_count": len(always), "garrisons_nothing_breaches": len(walls),
            "empty_base_breach_share": round(sum(1 for a in attack_pool if rules.battle(a, level, {}, level)["won"]) / len(attack_pool), 3)}


def mixed(rules: Rules, level: int, supply: int) -> dict[str, int]:
    """An even mix of what this level can train, without the Breacher."""
    units = [u for u in rules.unlocked_units(level) if rules.units[u]["max_per_army"] == 0]
    army = {u: supply // len(units) // rules.units[u]["supply"] for u in units}
    army[units[0]] += (supply - rules.supply_of(army)) // rules.units[units[0]]["supply"]
    return {u: n for u, n in army.items() if n > 0}


def numbers_curve(rules: Rules, level: int) -> list[dict[str, Any]]:
    """The same mix on both sides, the attacker's size changing: how much numbers decide, on open ground and at a base."""
    out = []
    home = rules.supply_limit(level)
    for percent in (50, 70, 85, 100, 115, 130, 150, 200, 300):
        a, d = mixed(rules, level, home * percent // 100), mixed(rules, level, home)
        field = rules.battle(a, level, d, level, base=False)
        base = rules.battle(a, level, d, level)
        out.append({"attacker_percent": percent, "field": "wins" if field["won"] else "loses",
                    "field_attacker_lost": round(rules.supply_of(field["fallen"]) / rules.supply_of(a), 2), "field_defender_lost": round(rules.supply_of(field["their_fallen"]) / rules.supply_of(d), 2),
                    "base": base["breach"], "base_damage": base["base_damage_bp"] / 100, "base_attacker_lost": round(rules.supply_of(base["fallen"]) / rules.supply_of(a), 2),
                    "base_defender_lost": round(rules.supply_of(base["their_fallen"]) / rules.supply_of(d), 2)})
    return out


def strength_gap(rules: Rules) -> list[dict[str, Any]]:
    """Build prompt target "Strength gap": a base 3 levels higher is 20% to 35% stronger in raw stats and under 20% after modifiers.
    Raw: towers plus a full march kept home. After: the lower attacker's underdog bonus (damage and HP) set against it."""
    out = []
    m = rules.c["modifiers"]
    for level in range(1, rules.c["max_level"] - 2):
        def colony(lv: int) -> list[dict[str, Any]]:
            stacks = rules.tower_stacks(lv, rules.towers_of(lv))
            return stacks + [rules.unit_stack(u, n, level=lv) for u, n in mixed(rules, lv, rules.supply_limit(lv)).items()]
        low, high = model.strength(colony(level)), model.strength(colony(level + 3))
        underdog_bp = FULL + min(3 * m["underdog_per_level_bp"], m["underdog_max_bp"])
        out.append({"level": level, "raw_percent": round(high * 100 / low - 100, 1), "after_percent": round(high * 100 * FULL / (low * underdog_bp) - 100, 1)})
    return out


def underdog(rules: Rules, steps: int, gaps: tuple[int, ...] = (0, 3, 5), sample: int = 120, seed: int = 2) -> list[dict[str, Any]]:
    """Build prompt targets "Underdog, 3 levels" (60%) and "5 levels" (35%): an attacker below with a fitting army
    (the best of the tried armies, as after a scout) reaches a Partial breach or better."""
    out = []
    for gap in gaps:
        for level in (3, 5, 7, 9, 10, 12):
            their = level + gap
            if their > rules.c["max_level"] or len(rules.unlocked_units(level)) < 2:
                continue
            pool = armies(rules, rules.supply_limit(level), rules.unlocked_units(level), steps)
            bases = rival_bases(rules, their)
            if len(bases) > sample:
                bases = random.Random(seed).sample(bases, sample)
            fitting = sum(1 for garrison, towers in bases if any(rules.battle(a, level, garrison, their, towers=towers)["won"] for a in pool))
            even = mixed(rules, level, rules.supply_limit(level))
            plain = sum(1 for garrison, towers in bases if rules.battle(even, level, garrison, their, towers=towers)["won"])
            full = [rules.battle(a, level, mixed(rules, their, rules.supply_limit(their)), their)["won"] for a in pool]
            out.append({"level": level, "their_level": their, "bases": len(bases), "fitting_army_breaches": round(fitting / len(bases), 3), "even_mix_breaches": round(plain / len(bases), 3),
                        "armies_that_breach_a_full_garrison": round(sum(full) / len(full), 3)})
    return out


def exploits(rules: Rules, level: int = 9) -> dict[str, Any]:
    out: dict[str, Any] = {"level": level}
    limit = rules.supply_limit(level)
    home = mixed(rules, level, limit)
    army = mixed(rules, level, limit * 3 // 2)

    # One march against the same troops split in two (the garrison's losses stay, towers and walls come back, and a counted hit digs the defender in).
    whole = rules.battle(army, level, home, level)
    half = {u: n // 2 for u, n in army.items() if n // 2}
    first = rules.battle(half, level, home, level)
    left = {u: n - first["their_fallen"].get(u, 0) for u, n in home.items()}
    counted = first["won"] or rules.supply_of(half) * 2 >= limit
    second = rules.battle(half, level, left, level, hits_taken=1 if counted else 0)
    out["split_march"] = {"army_percent_of_garrison": 150, "whole": {"breach": whole["breach"], "damage": whole["base_damage_bp"], "lost_supply": rules.supply_of(whole["fallen"])},
                          "two_halves": [{"breach": r["breach"], "damage": r["base_damage_bp"], "lost_supply": rules.supply_of(r["fallen"])} for r in (first, second)]}

    # One-unit attacks: what they cost, what they do, whether they count as hits.
    one = rules.battle({"aegis_walker": 1}, level, home, level)
    out["one_unit_attack"] = {"breach": one["breach"], "counts_as_hit": bool(one["won"] or 2 * 2 >= limit), "defender_lost": one["their_fallen"],
                              "cost": rules.loss_cost(one["fallen"], one["wounded"], level), "scout_costs_energy": rules.c["march"]["scout_energy"]}
    alone = rules.battle({"aegis_walker": 1}, level, {}, level)
    out["one_unit_attack_on_an_empty_base"] = {"breach": alone["breach"], "damage": alone["base_damage_bp"]}

    # The cheapest losing attack that still counts as a hit: what a friend pays to dig a colony in and use up its hit budget.
    cheap = {"aegis_walker": 1}
    while rules.supply_of(cheap) * 2 < limit:
        cheap["aegis_walker"] += 1
    sham = rules.battle(cheap, level, home, level)
    per_hit = rules.loss_cost(sham["fallen"], sham["wounded"], level)
    fair, mods = rules.c["fairness"], rules.c["modifiers"]
    out["sham_hits"] = {"army": cheap, "breach": sham["breach"], "cost_per_hit": per_hit, "hits_to_close_the_colony": fair["hits_total"], "cost_to_close": per_hit * fair["hits_total"],
                        "dig_in_bought_percent": min(fair["hits_total"] * mods["dig_in_per_hit_bp"], mods["dig_in_max_bp"]) / 100,
                        "defender_lost_supply": rules.supply_of(sham["their_fallen"]), "a_full_march_costs": rules.cost_of_army(home, level)}

    # Shelter everything against keeping the garrison home, by how strong the attacker is.
    stock = typical_open_stock(rules, level)
    rows = []
    for percent in (60, 100, 150, 300):
        attacker = mixed(rules, level, limit * percent // 100)
        def bill(r: dict[str, Any]) -> dict[str, Any]:
            return {"breach": r["breach"], "loot": raid_value(rules, r, level, level, stock)[0], "troops_lost": rules.loss_cost(r["their_fallen"], r["their_wounded"], level),
                    "attacker_lost": rules.loss_cost(r["fallen"], r["wounded"], level)}
        rows.append({"attacker_percent": percent, "garrison_home": bill(rules.battle(attacker, level, home, level)), "all_sheltered": bill(rules.battle(attacker, level, {}, level))})
    out["shelter"] = {"shelter_holds_supply": rules.shelter_limit(level), "march_supply": limit, "army_limit": rules.army_limit(level, level, level, level), "open_stock": stock, "cases": rows}

    # Boosts, a commander, dig-in, revenge: the smallest army of the even mix that breaches a full garrison of the same mix.
    notes = {b["id"]: b for b in rules.c["boosts"]}
    war, ward = notes["war_note"]["attack_bp"], notes["ward_note"]["defense_bp"]
    best_commander = max(c["passive"]["max_bp"] for c in rules.c["commanders"]["list"])
    cases = {}
    for label, kwargs in (("none", {}), ("war_note", {"note_bp": war}), ("ward_note", {"ward_bp": ward}), ("both", {"note_bp": war, "ward_bp": ward}),
                          ("commander", {"commander": ("swarm", best_commander)}), ("dig_in_5", {"hits_taken": 5}), ("revenge", {"revenge": True})):
        cases[label] = next((p for p in range(40, 301, 2) if rules.battle(mixed(rules, level, limit * p // 100), level, home, level, **kwargs)["won"]), None)
    out["smallest_winning_percent"] = cases

    helped = {}
    for extra in (0, 25, 50, 100):
        helped[extra] = next((p for p in range(40, 401, 2) if rules.battle(mixed(rules, level, limit * p // 100), level, home, level,
                                                                          reinforcements=mixed(rules, level, limit * extra // 100) if extra else None)["won"]), None)
    out["smallest_winning_percent_by_reinforcement_percent"] = helped
    return out


def snowball(rules: Rules, level: int = 9) -> dict[str, Any]:
    """Does winning make the next win easier? The same attacker hits the same rival again and again with what it has
    left, healing nothing; the rival regrows a quarter of what it is missing in between and digs in."""
    army = mixed(rules, level, rules.supply_limit(level))
    garrison = rules.rival_garrison(level, {"aegis_walker": 50, "bulwark_mech": 30, "hornet_gunship": 20})
    full = dict(garrison)
    regrow = rules.c["rivals"]["regrow_bp"]
    rows = []
    for hit in range(6):
        r = rules.battle(army, level, garrison, level, hits_taken=hit)
        rows.append({"hit": hit + 1, "attacker_supply": rules.supply_of(army), "garrison_supply": rules.supply_of(garrison), "breach": r["breach"], "attacker_lost": rules.supply_of(r["fallen"])})
        army = r["survivors"]
        garrison = {u: n - r["their_fallen"].get(u, 0) for u, n in garrison.items()}
        garrison = {u: n + ((full[u] - n) * regrow + FULL - 1) // FULL for u, n in garrison.items()}
        if not army:
            break
    return {"level": level, "hits": rows}


def alive(result: dict[str, Any]) -> bool:
    """A breach somebody walks away from."""
    return bool(result["won"]) and bool(result["survivors"])


def contest(rules: Rules, steps: int = 3) -> list[dict[str, Any]]:
    """Where the choice of army decides the result: against an even-mix garrison of a given size (percent of a march),
    the share of all tried armies that breach with survivors, and the share that would have breached with nobody left."""
    out = []
    for level in (5, 9, 13):
        march = rules.supply_limit(level)
        pool = armies(rules, march, rules.unlocked_units(level), steps)
        for percent in (40, 60, 80, 100, 120):
            results = [rules.battle(a, level, mixed(rules, level, march * percent // 100), level) for a in pool]
            out.append({"level": level, "garrison_percent_of_march": percent, "armies": len(pool),
                        "armies_that_breach_and_survive": round(sum(1 for r in results if alive(r)) / len(pool), 2),
                        "armies_wiped_out_after_partial_damage": round(sum(1 for r in results if not r["survivors"] and r["base_damage_bp"] >= rules.fight["breach"]["partial"]["damage_bp"]) / len(pool), 2)})
    return out


def rivals(rules: Rules, steps: int = 3, sample: int = 60, seed: int = 1) -> list[dict[str, Any]]:
    """Raiding computer rivals of one's own level, counting only breaches with survivors: the one best army picked blind,
    the best army for each base after a scout, the even mix a careless player sends, and the median of all armies."""
    out = []
    for level in (5, 9, 13):
        march = rules.supply_limit(level)
        pool = armies(rules, march, rules.unlocked_units(level), steps)
        bases = rival_bases(rules, level)
        bases = random.Random(seed).sample(bases, min(sample, len(bases)))
        stock = typical_open_stock(rules, level)
        results = [[rules.battle(a, level, g, level, towers=t) for g, t in bases] for a in pool]

        def net(r: dict[str, Any]) -> int:
            return raid_value(rules, r, level, level, stock)[2] if alive(r) else -rules.loss_cost(r["fallen"], r["wounded"], level)
        blind = max(range(len(pool)), key=lambda i: sum(net(r) for r in results[i]))
        best = [max(range(len(pool)), key=lambda i: net(results[i][j])) for j in range(len(bases))]
        even = [rules.battle(mixed(rules, level, march), level, g, level, towers=t) for g, t in bases]
        shares = sorted(sum(1 for r in row if alive(r)) / len(bases) for row in results)
        lost = lambda rs: round(sum(rules.supply_of(r["fallen"]) for r in rs) / (march * len(rs)), 2)
        scouted = [results[best[j]][j] for j in range(len(bases))]
        out.append({"level": level, "garrison": rules.rival_garrison_supply(level), "march": march, "bases": len(bases), "fights": len(pool) * len(bases),
                    "blind_army": name(pool[blind]), "blind_wins": round(sum(1 for r in results[blind] if alive(r)) / len(bases), 2),
                    "scouted_wins": round(sum(1 for r in scouted if alive(r)) / len(bases), 2), "even_mix_wins": round(sum(1 for r in even if alive(r)) / len(bases), 2),
                    "median_army_wins": round(shares[len(shares) // 2], 2), "blind_lost_share": lost(results[blind]), "scouted_lost_share": lost(scouted),
                    "blind_net": round(sum(net(r) for r in results[blind]) / len(bases)), "scouted_net": round(sum(max(net(r), 0) for r in scouted) / len(bases)),
                    "even_mix_net": round(sum(net(r) for r in even) / len(bases))})
    return out


def report(steps: int, quick: bool = False, rules: Rules | None = None) -> dict[str, Any]:
    rules = rules or Rules()
    levels = [level for level in ((5, 9) if quick else LEVELS) if len(rules.unlocked_units(level)) > 1]
    return {"units": unit_table(rules),
            "field_game": [field_game(rules, level, steps) for level in levels],
            "base_game": [base_game(rules, level, steps) for level in levels],
            "scouting": [scouting(rules, level, steps, gap) for level in levels for gap in ((0,) if quick else (0, 2)) if level + gap <= rules.c["max_level"]],
            "numbers": {level: numbers_curve(rules, level) for level in levels},
            "strength_gap": strength_gap(rules), "underdog": [] if quick else underdog(rules, steps),
            "contest": contest(rules, 2 if quick else 3), "rivals": rivals(rules, 2 if quick else 3, 20 if quick else 60),
            "exploits": exploits(rules), "snowball": snowball(rules)}


def show(out: dict[str, Any]) -> None:
    for key, value in out.items():
        print(f"\n== {key} ==")
        if isinstance(value, list):
            for row in value:
                print(" ", json.dumps(row))
        elif isinstance(value, dict):
            for k, v in value.items():
                if isinstance(v, list):
                    print(f"  {k}:")
                    for row in v:
                        print("   ", json.dumps(row))
                else:
                    print(f"  {k}: {json.dumps(v)}")
        else:
            print(" ", json.dumps(value))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("what", choices=["fight", "agree"])
    parser.add_argument("--steps", type=int, default=4)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    if args.what == "agree":
        problems = agree(godot=args.godot)
        print("\n".join(problems[:10]) if problems else "the model and the game agree on every fight and economy curve tried")
        return 1 if problems else 0
    out = report(args.steps, args.quick)
    if args.json:
        print(json.dumps(out, indent=1))
    else:
        show(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
