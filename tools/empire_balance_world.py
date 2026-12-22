#!/usr/bin/env python3
"""Balance of the empire game beyond one fight: the economy, a population of players, tension,
the two citadels and the Rift (docs/BALANCE.md has the findings).

    python3 tools/empire_balance_world.py economy
    python3 tools/empire_balance_world.py population [--players 280] [--days 60] [--seeds 3]
    python3 tools/empire_balance_world.py citadels
    python3 tools/empire_balance_world.py rift          # plays the lane stages in the reference model, about 40 s
    python3 tools/empire_balance_world.py targets       # the build prompt's fairness targets that can be checked offline
    ... --set growth.build_time_bp=14500 --set army.limit_supply=40     # try a config change without editing the file

The economy tables are exact: they are the game's own formulas (checked against the GDScript).
The population is a model, not the game: players are a list of building levels, stores and an
army, they act in ten-minute steps while they are active, and its three guesses are named in
MODEL below. tools/empire_pace.gd plays the real game for one player; docs/BALANCE.md compares
the two.
"""
from __future__ import annotations

import argparse
import copy
import json
import random
import statistics
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import empire_balance as fights  # noqa: E402
from empire_balance_model import DAY, FULL, HOUR, Rules, grow  # noqa: E402

REPO = Path(__file__).resolve().parents[1]

# What the population model assumes and the config doesn't say. All provisional.
MODEL = {
    "marches_per_active_hour": 7.5,   # tools/empire_pace.gd's player fights 7.1 to 7.6 times an active hour over 30 days
    "rift_tries_per_active_hour": 4,  # the same player plays a Rift level every 15 minutes
    "rift_depth_per_nexus": 3,        # and clears up to 3 levels per Nexus level (the Rift's own curve isn't wired to the lanes yet)
    "load_per_supply": 7,             # a mixed march's carry, before the Nexus multiplier
    "pass_production_bp": 500, "pass_build_speed_bp": 500,       # build prompt: the season pass
    "packs_hours_per_week": 12,       # build prompt: both weekly packs are worth at most half a day of normal play
}

# Hours active a day, how the day is split, who they are. "skilled" scouts, counters and plays the right note.
STYLES = {
    "30 minutes": {"hours": 0.5, "sessions": 2, "raids": 0.1, "skilled": False},
    "2 hours": {"hours": 2, "sessions": 2, "raids": 0.15, "skilled": False},
    "4 hours": {"hours": 4, "sessions": 2, "raids": 0.2, "skilled": False},
    "4 hours, skilled": {"hours": 4, "sessions": 2, "raids": 0.2, "skilled": True},
    "8 hours": {"hours": 8, "sessions": 2, "raids": 0.2, "skilled": False},
    "12 hours": {"hours": 12, "sessions": 1, "raids": 0.2, "skilled": False},
    "light spender": {"hours": 2, "sessions": 2, "raids": 0.15, "skilled": False, "pass": True},
    "max spender": {"hours": 2, "sessions": 2, "raids": 0.15, "skilled": False, "pass": True, "packs": True},
    "raider": {"hours": 4, "sessions": 2, "raids": 0.7, "skilled": True},
    "turtle": {"hours": 4, "sessions": 2, "raids": 0.0, "skilled": False, "turtle": True},
}
PRODUCERS = {"alloy_extractor": "alloy", "fusion_reactor": "energy"}


def with_changes(changes: list[str]) -> Rules:
    """The config with "a.b.c=value" changes applied (value is JSON)."""
    empire = json.loads((REPO / "config" / "balance" / "empire.json").read_text(encoding="utf-8"))
    for change in changes:
        path, value = change.split("=", 1)
        at = empire
        keys = path.split(".")
        for key in keys[:-1]:
            at = next(item for item in at if item.get("id") == key) if isinstance(at, list) else at[key]
        at[keys[-1]] = json.loads(value)
    return Rules(empire=empire)


def units_grown(rules: Rules, level: int) -> Rules:
    """A proposal, not a rule: units gain HP and attack with level as towers do (base_defense.level_growth_bp), for fights at one level."""
    empire = copy.deepcopy(rules.c)
    for unit in empire["units"]:
        for key in ("hp_x100", "attack_x100"):
            unit[key] = grow(unit[key], empire["base_defense"]["level_growth_bp"], level - 1)
    return Rules(empire=empire)


def scaled(rules: Rules, build_time: float = 1.0, cost: float = 1.0) -> Rules:
    """The same rules with every building's base time and cost multiplied: what a proposal would do."""
    empire = copy.deepcopy(rules.c)
    for building in empire["buildings"]:
        building["build_s"] = int(building["build_s"] * build_time)
        building["cost"] = {k: int(v * cost) for k, v in building["cost"].items()}
    return Rules(empire=empire)


# --- the economy, exactly ---------------------------------------------------------

def all_buildings(rules: Rules) -> list[str]:
    return [b["id"] for b in rules.c["buildings"] for _ in range(b["max_count"])]


def economy(rules: Rules) -> dict[str, Any]:
    rows = []
    kinds = all_buildings(rules)
    builders = rules.c["builders"]
    seconds_so_far = 0
    for level in range(1, rules.c["max_level"]):
        made = sum(rules.per_hour(PRODUCERS[k], level) for k in kinds if k in PRODUCERS)
        cost = sum(sum(rules.building_cost(k, level + 1).values()) for k in kinds if rules.buildings[k]["unlock_nexus"] <= level)
        seconds = sum(rules.building_s(k, level + 1) for k in kinds if rules.buildings[k]["unlock_nexus"] <= level)
        seconds_so_far += seconds
        extractor = sum(rules.building_cost("alloy_extractor", level + 1).values())
        gain = rules.per_hour("alloy", level + 1) - rules.per_hour("alloy", level)
        march = rules.supply_limit(level)
        army = rules.army_limit(level, level, level if level >= 3 else 0, level if level >= 4 else 0)
        monster = sum(grow(v, rules.c["map"]["reward_growth_bp"], level - 1) for v in rules.c["map"]["monster_reward"].values())
        carry = grow(march * MODEL["load_per_supply"], rules.c["growth"]["load_bp"], level - 1)
        cap = sum(rules.storage(res, level, level) for res in ("alloy", "energy"))
        rows.append({"level": level, "made_per_hour": made, "next_level_cost": cost, "hours_of_production_to_pay": round(cost / made, 1),
                     "next_level_builder_hours": round(seconds / HOUR, 1), "days_to_next_with_builders_always_busy": round(seconds / builders / DAY, 2),
                     "day_reached_next_at_best": round(seconds_so_far / builders / DAY, 1), "extractor_payback_hours": round(extractor / max(gain, 1), 1),
                     "march_supply": march, "army_limit": army, "army_in_marches": round(army / march, 2), "full_army_cost": army * 9,
                     "army_cost_in_hours_of_production": round(army * 9 / made, 1),
                     "one_monster_pays": monster, "monster_in_hours_of_production": round(min(monster, carry) / made, 2), "march_carries": carry,
                     "stores_hold": cap, "unsecured_when_full_in_hours_of_production": round((cap - 2 * rules.secured(level)) / made, 1),
                     "full_marches_to_empty_a_full_store": round((cap - 2 * rules.secured(level)) / carry, 1)})
    rift = rules.c["rift"]
    yield_each = sum(rift["yield_per_level"].values())
    return {"levels": rows, "rift_yield_per_hour_at_depth": {depth: yield_each * min(depth, rift["yield_levels_max"]) for depth in (5, 10, 20, 40)},
            "rift_first_clear_at_depth": {depth: sum(grow(v, rift["first_clear_growth_bp"], min(depth, rift["first_clear_growth_levels"]) - 1) for k, v in rift["first_clear"].items() if k in ("alloy", "energy")) for depth in (1, 10, 20, 40)}}


def raid_economy(rules: Rules, steps: int = 3) -> list[dict[str, Any]]:
    """Build prompt targets: "Raiding pays" (a winning even-level raid's loot is at least 5 times its healing and retraining),
    "Attacker recovery" (healing it takes at most 15 minutes) and "Farming weaker players" (targets 5 or more levels below
    earn at most 25% of the loot per hour of even-level raiding). The army is the best single army against this level's
    rival bases, as a player learns to bring; the target holds a rival's usual unsecured stock."""
    out = []
    march = rules.c["march"]
    trip = 2 * (march["base_s"] + march["per_tile_s"] * rules.c["map"]["near_tiles"])
    for level in (5, 7, 9, 12, 15):
        row: dict[str, Any] = {"level": level}
        for label, gap in (("even", 0), ("five_below", -5)):
            their = level + gap
            if their < 1:
                continue
            pool = fights.armies(rules, rules.supply_limit(level), rules.unlocked_units(level), steps)
            bases = fights.rival_bases(rules, their)
            bases = random.Random(3).sample(bases, min(len(bases), 60))
            stock = fights.typical_open_stock(rules, their)
            best, best_net = None, None
            for army in pool:
                results = [rules.battle(army, level, g, their, towers=t) for g, t in bases]
                net = sum(fights.raid_value(rules, r, level, their, stock)[2] for r in results)
                if best_net is None or net > best_net:
                    best, best_net = results, net
            won = [r for r in best if r["won"]]
            loot = [fights.raid_value(rules, r, level, their, stock)[0] for r in won]
            cost = [fights.raid_value(rules, r, level, their, stock)[1] for r in won]
            heal = [rules.recovery_s(r["fallen"], r["wounded"])[0] for r in won]
            retrain = [rules.recovery_s(r["fallen"], r["wounded"])[1] for r in won]
            if not won:
                row[label] = {"wins": 0}
                continue
            mean = statistics.mean
            cycle = trip + mean(heal)
            row[label] = {"wins": round(len(won) / len(best), 2), "loot": round(mean(loot)), "heal_and_retrain_cost": round(mean(cost)), "loot_over_cost": round(mean(loot) / max(mean(cost), 1), 1),
                          "heal_minutes": round(mean(heal) / 60, 1), "retrain_minutes": round(mean(retrain) / 60, 1), "loot_per_hour": round(mean(loot) * HOUR / cycle),
                          "worst_loot_over_cost": round(min(lo / max(co, 1) for lo, co in zip(loot, cost)), 1)}
        if "five_below" in row and row["five_below"].get("wins") and row["even"].get("wins"):
            # A stronger attacker's repeat hits pay 100%, 60%, 30% and stop at 3 per 12 hours: the first hit is the best case for the farmer.
            row["farming_share_of_even_loot_per_hour"] = round(row["five_below"]["loot_per_hour"] / row["even"]["loot_per_hour"], 2)
        out.append(row)
    return out


# --- a population -------------------------------------------------------------------

class Player:
    def __init__(self, rules: Rules, style: str, rng: random.Random, index: int):
        self.style, self.who, self.index = style, STYLES[style], index
        self.levels: dict[str, list[int]] = {}
        for kind in rules.c["start"]["buildings"]:
            self.levels.setdefault(kind, []).append(1)
        self.res = {"alloy": float(rules.c["start"]["resources"]["alloy"]), "energy": float(rules.c["start"]["resources"]["energy"])}
        self.held_s = 0.0
        self.busy: list[tuple[float, str, int]] = []  # (ends, kind, which)
        self.army = float(rules.supply_of(rules.c["start"]["units"]))
        self.hunts = self.raids_won = 0
        self.rift = 0
        self.attacked_anyone = False
        self.ledger = {"made": 0.0, "hunts": 0.0, "raids": 0.0, "rift": 0.0, "packs": 0.0, "overflow": 0.0, "buildings": 0.0, "troops": 0.0, "lost_to_raids": 0.0}
        self.fights = {"attacks": 0, "attacks_won": 0, "defenses": 0, "defenses_lost": 0, "defenses_asleep": 0, "defenses_lost_asleep": 0, "close": 0}
        self.by_level: dict[int, list[float]] = {}
        self.offset = rng.random() * 4 * HOUR
        self.active_s = 0.0
        self.idle_builder_s = 0.0

    def nexus(self) -> int:
        return self.levels["command_nexus"][0]

    def progress(self) -> int:
        return sum(sum(v) for v in self.levels.values())


def sessions(player: Player) -> list[tuple[float, float]]:
    """(start, end) of today's sittings in seconds of the day: spread over the waking day, the long ones back to back."""
    count, hours = player.who["sessions"], player.who["hours"]
    each = hours * HOUR / count
    starts = [8 * HOUR + player.offset] if count == 1 else [8 * HOUR + player.offset, 19 * HOUR + player.offset * 0.25]
    return [(s, min(s + each, DAY)) for s in starts]


def thresholds(rules: Rules) -> dict[tuple[int, bool, bool], int]:
    """For each level and (attacker skilled, defender skilled): the smallest march, as a percent of the garrison's supply, that
    breaches with survivors. Careless: an even mix, no note. Skilled attacker: the best of the armies tried, War Note.
    Skilled defender: the best garrison mix among a few, Ward Note."""
    notes = {b["id"]: b for b in rules.c["boosts"]}
    out = {}
    for level in (3, 5, 9, 13):
        march = rules.supply_limit(level)
        even = fights.mixed(rules, level, march)
        units = rules.unlocked_units(level)
        strong = max(fights.armies(rules, march, units, 2, titan=False), key=lambda g: next((p for p in range(40, 400, 10) if _alive(rules.battle(fights.mixed(rules, level, march * p // 100), level, g, level))), 400))
        for a_skill in (False, True):
            for d_skill in (False, True):
                garrison = strong if d_skill else even
                ward = notes["ward_note"]["defense_bp"] if d_skill else 0
                found = 400
                for percent in range(30, 400, 4):
                    size = march * percent // 100
                    pool = fights.armies(rules, size, units, 3) if a_skill else [fights.mixed(rules, level, size)]
                    note = notes["war_note"]["attack_bp"] if a_skill else 0
                    if any(_alive(rules.battle(a, level, garrison, level, note_bp=note, ward_bp=ward)) for a in pool):
                        found = percent
                        break
                out[(level, a_skill, d_skill)] = found
        out[(level, "empty")] = next((p for p in range(4, 200, 2) if _alive(rules.battle(fights.mixed(rules, level, max(march * p // 100, 2)), level, {}, level))), 200)
    return out


_alive = fights.alive


def _near(level: int) -> int:
    return min((3, 5, 9, 13), key=lambda known: abs(known - level))


def population(rules: Rules, players: int = 280, days: int = 60, seed: int = 1, table: dict | None = None, mix: dict[str, int] | None = None) -> dict[str, Any]:
    rng = random.Random(seed)
    table = table or thresholds(rules)
    kinds = {b["id"]: b for b in rules.c["buildings"]}
    styles = list(STYLES)
    people = [Player(rules, styles[i % len(styles)] if mix is None else rng.choices(list(mix), list(mix.values()))[0], rng, i) for i in range(players)]
    marks: dict[int, dict[str, Any]] = {}
    protected_hits = 0
    step = 600
    taper = rules.c["taper"]

    def pays(count: int, kind: str) -> float:
        for i, limit in enumerate(taper[kind + "_steps"]):
            if count <= limit:
                return taper["pays_bp"][i] / FULL
        return taper["pays_bp"][-1] / FULL

    def gain(p: Player, amount: float, source: str) -> None:
        """Resources come in as Alloy and Energy by the production's own split, up to the stores."""
        nexus = p.nexus()
        for res, part in (("alloy", 0.6), ("energy", 0.4)):
            cap = rules.storage(res, p.levels["warehouse"][0], nexus)
            fits = max(min(amount * part, cap - p.res[res]), 0.0)
            p.res[res] += fits
            p.ledger[source] += fits
            p.ledger["overflow"] += amount * part - fits
            p.by_level.setdefault(nexus, [0.0, 0.0])[0] += fits

    def spend(p: Player, cost: dict[str, int], sink: str) -> None:
        for res, amount in cost.items():
            if res in p.res:
                p.res[res] -= amount
                p.ledger[sink] += amount
                p.by_level.setdefault(p.nexus(), [0.0, 0.0])[1] += amount

    def made_per_hour(p: Player) -> float:
        bonus = 1 + (MODEL["pass_production_bp"] / FULL if p.who.get("pass") else 0)
        return bonus * sum(rules.per_hour(PRODUCERS[k], lv) for k in PRODUCERS for lv in p.levels.get(k, []))

    def finish(p: Player, now: float) -> None:
        for job in [j for j in p.busy if j[0] <= now]:
            p.busy.remove(job)
            if job[2] < 0:
                p.levels.setdefault(job[1], []).append(1)
            else:
                p.levels[job[1]][job[2]] += 1

    def build(p: Player, now: float) -> None:
        """Starts the cheapest thing it can pay for on every free builder, as tools/empire_pace.gd's player does."""
        while len(p.busy) < rules.c["builders"]:
            nexus, options = p.nexus(), []
            working = {(j[1], j[2]) for j in p.busy}
            for kind, building in kinds.items():
                have = p.levels.get(kind, [])
                pending = sum(1 for j in p.busy if j[1] == kind and j[2] < 0)
                if building["unlock_nexus"] <= nexus and len(have) + pending < building["max_count"]:
                    options.append((sum(rules.building_cost(kind, 1).values()), kind, -1, 1))
                for which, level in enumerate(have):
                    if (kind, which) in working or level >= rules.c["max_level"] or (kind != "command_nexus" and level >= nexus):
                        continue
                    options.append((sum(rules.building_cost(kind, level + 1).values()), kind, which, level + 1))
            options = [o for o in sorted(options) if all(p.res.get(res, 0) >= amount for res, amount in rules.building_cost(o[1], o[3]).items() if res in p.res)]
            if not options:
                return
            _, kind, which, level = options[0]
            spend(p, rules.building_cost(kind, level), "buildings")
            speed = 1 + (MODEL["pass_build_speed_bp"] / FULL if p.who.get("pass") else 0)
            p.busy.append((now + rules.building_s(kind, level) / speed, kind, which))

    def army_limit(p: Player) -> int:
        level = lambda kind: max(p.levels.get(kind, [0]))  # noqa: E731
        return rules.army_limit(p.nexus(), level("barracks"), level("vehicle_factory"), level("airfield"))

    def train(p: Player) -> None:
        missing = army_limit(p) - p.army
        cost_each = 9.0
        can = min(missing, max(min(p.res["alloy"] / (cost_each * 0.67), p.res["energy"] / (cost_each * 0.33)), 0))
        if can > 0:
            spend(p, {"alloy": can * cost_each * 0.67, "energy": can * cost_each * 0.33}, "troops")
            p.army += can

    def raid(p: Player, now: float, day: int) -> None:
        nonlocal protected_hits
        level = p.nexus()
        targets = [q for q in people if q is not p and abs(q.nexus() - level) <= 2 and not is_protected(q, day)]
        if not targets:
            return
        q = rng.choice(targets)
        p.attacked_anyone = True
        if is_protected(q, day):
            protected_hits += 1
        march = min(p.army, rules.supply_limit(level))
        asleep = not is_active(q, now)
        out = 0.0 if asleep or q.who.get("turtle") else min(q.army, 2 * rules.supply_limit(q.nexus()))
        home = q.army - out
        key = _near(level)
        need = table[(key, "empty")] * rules.supply_limit(level) / 100 if home < 1 else table[(key, p.who["skilled"], q.who["skilled"])] * home / 100
        other = table[(key, "empty")] * rules.supply_limit(level) / 100 if home < 1 else table[(key, not p.who["skilled"], q.who["skilled"])] * home / 100
        won = march >= need
        p.fights["attacks"] += 1
        q.fights["defenses"] += 1
        q.fights["defenses_asleep"] += 1 if asleep else 0
        if (march >= need) != (march >= other):
            p.fights["close"] += 1  # the attacker's choices decided this one
        if won:
            p.fights["attacks_won"] += 1
            q.fights["defenses_lost"] += 1
            q.fights["defenses_lost_asleep"] += 1 if asleep else 0
            p.raids_won += 1
            gap = q.nexus() - level
            share = rules.loot_share_bp(level, q.nexus(), "total") / FULL
            carry = grow(int(march * 0.6 * MODEL["load_per_supply"]), rules.c["growth"]["load_bp"], level - 1)
            open_stock = sum(max(q.res[res] - rules.secured(q.levels["warehouse"][0]), 0) for res in q.res)
            loot = min(carry, open_stock * share) * pays(p.raids_won, "raids")
            taken = min(loot, open_stock)
            for res in q.res:
                part = max(q.res[res] - rules.secured(q.levels["warehouse"][0]), 0) / max(open_stock, 1)
                q.res[res] -= taken * part
            q.ledger["lost_to_raids"] += taken
            gain(p, loot, "raids")
            p.army -= march * 0.4 * 0.2
            q.army -= home * 0.3
            _ = gap
        else:
            p.army -= march * 0.2
            q.army -= min(home, march) * 0.2 * 0.3

    def is_protected(q: Player, day: int) -> bool:
        fair = rules.c["fairness"]
        return not q.attacked_anyone and q.nexus() < fair["protected_until_nexus"] and day * DAY < fair["protected_s"]

    def is_active(q: Player, now: float) -> bool:
        second = now % DAY
        return any(start <= second < end for start, end in sessions(q))

    for day in range(days):
        for p in people:
            p.hunts = p.raids_won = 0
            if p.who.get("packs") and day % 7 == 0:
                gain(p, made_per_hour(p) * MODEL["packs_hours_per_week"], "packs")
        events = []
        for p in people:
            for start, end in sessions(p):
                t = start
                while t < end:
                    events.append((day * DAY + t, p.index))
                    t += step
        events.sort()
        last_seen = {p.index: getattr(p, "last_seen", 0.0) for p in people}
        for now, index in events:
            p = people[index]
            away = now - last_seen[index]
            last_seen[index] = now
            finish(p, now)
            p.held_s = min(p.held_s + away, rules.c["economy"]["held_s"]) if away > step else away
            made = made_per_hour(p) * p.held_s / HOUR
            gain(p, made, "made")
            gain(p, sum(rules.c["rift"]["yield_per_level"].values()) * min(p.rift, rules.c["rift"]["yield_levels_max"]) * min(away, rules.c["rift"]["yield_hours_max"] * HOUR) / HOUR, "rift")
            p.held_s = 0
            p.active_s += step
            # The Rift: a level every quarter of an hour while there are levels this Nexus can clear.
            if rng.random() < MODEL["rift_tries_per_active_hour"] * step / HOUR and p.rift < MODEL["rift_depth_per_nexus"] * p.nexus():
                p.rift += 1
                first = rules.c["rift"]["first_clear"]
                gain(p, sum(grow(first[res], rules.c["rift"]["first_clear_growth_bp"], min(p.rift, rules.c["rift"]["first_clear_growth_levels"]) - 1) for res in ("alloy", "energy")), "rift")
            # Marches: hunts and raids.
            marches = MODEL["marches_per_active_hour"] * step / HOUR
            count = int(marches) + (1 if rng.random() < marches - int(marches) else 0)
            for _ in range(count):
                if p.army < rules.supply_limit(p.nexus()) * 0.5:
                    break
                if rng.random() < p.who["raids"] and not (is_protected(p, day) and p.who["raids"] < 0.5):
                    raid(p, now, day)
                else:
                    p.hunts += 1
                    tier = min(max(p.nexus() + p.hunts // rules.c["map"]["hunts_per_tier"] - 1, 1), p.nexus() + rules.c["map"]["tier_above_nexus"])
                    reward = sum(grow(v, rules.c["map"]["reward_growth_bp"], tier - 1) for v in rules.c["map"]["monster_reward"].values())
                    carry = grow(int(min(p.army, rules.supply_limit(p.nexus())) * MODEL["load_per_supply"]), rules.c["growth"]["load_bp"], p.nexus() - 1)
                    gain(p, min(reward, carry) * pays(p.hunts, "hunts"), "hunts")
            train(p)
            before = len(p.busy)
            build(p, now)
            if before < rules.c["builders"] and len(p.busy) < rules.c["builders"]:
                p.idle_builder_s += step
        for p in people:
            p.last_seen = last_seen[p.index]
        if day + 1 in (1, 3, 7, 14, 30, 60, 90, days):
            marks[day + 1] = snapshot(people)
    by_level: dict[int, list[float]] = {}
    for p in people:
        for level, (source, sink) in p.by_level.items():
            row = by_level.setdefault(level, [0.0, 0.0])
            row[0] += source
            row[1] += sink
    return {"days": days, "players": players, "seed": seed, "marks": marks, "protected_players_hit": protected_hits,
            "sources_over_sinks_by_nexus": {level: round(a / b, 2) for level, (a, b) in sorted(by_level.items()) if b > 0},
            "styles": summary(people, days)}


def snapshot(people: list[Player]) -> dict[str, Any]:
    out = {}
    for style in STYLES:
        group = [p for p in people if p.style == style]
        if group:
            out[style] = {"nexus": statistics.median(p.nexus() for p in group), "progress": round(statistics.mean(p.progress() for p in group), 1),
                          "nexus_max": max(p.nexus() for p in group)}
    return out


def summary(people: list[Player], days: int) -> dict[str, Any]:
    out = {}
    for style in STYLES:
        group = [p for p in people if p.style == style]
        if not group:
            continue
        total = lambda key: sum(p.ledger[key] for p in group)  # noqa: E731
        fought = lambda key: sum(p.fights[key] for p in group)  # noqa: E731
        earned = total("made") + total("hunts") + total("raids") + total("rift") + total("packs")
        hours = sum(p.active_s for p in group) / HOUR
        out[style] = {"earned_share": {k: round(total(k) / max(earned, 1), 2) for k in ("made", "hunts", "raids", "rift", "packs")},
                      "overflow_share_of_income": round(total("overflow") / max(earned + total("overflow"), 1), 2),
                      "builders_idle_share_of_active_time": round(sum(p.idle_builder_s for p in group) / max(sum(p.active_s for p in group), 1), 2),
                      "attacks_won": round(fought("attacks_won") / max(fought("attacks"), 1), 2), "attacks_per_active_hour": round(fought("attacks") / max(hours, 1), 2),
                      "attacks_their_choices_decided": round(fought("close") / max(fought("attacks"), 1), 2),
                      "defenses_per_day": round(fought("defenses") / len(group) / days, 2), "defenses_lost": round(fought("defenses_lost") / max(fought("defenses"), 1), 2),
                      "asleep_defenses_lost": round(fought("defenses_lost_asleep") / max(fought("defenses_asleep"), 1), 2),
                      "lost_to_raids_share_of_income": round(total("lost_to_raids") / max(earned, 1), 3)}
    return out


def marathon(rules: Rules, players: int, seeds: int, table: dict | None = None) -> dict[str, Any]:
    """For the owner's choice on "Marathon progress": the rules as they are, and two changes that would loosen who is held back."""
    table = table or thresholds(rules)
    out = {}
    variants = {"as configured": rules}
    for label, variant in variants.items():
        rows = {}
        runs = [population(variant, players, 60, seed, table) for seed in range(1, seeds + 1)]
        for day in (7, 30, 60):
            rows[day] = {style: {"nexus": statistics.mean(r["marks"][day][style]["nexus"] for r in runs), "progress": round(statistics.mean(r["marks"][day][style]["progress"] for r in runs), 1),
                                 "spread": round(max(r["marks"][day][style]["progress"] for r in runs) - min(r["marks"][day][style]["progress"] for r in runs), 1)}
                         for style in ("30 minutes", "2 hours", "4 hours", "8 hours", "12 hours", "light spender", "max spender", "raider", "turtle")}
            base2, base4, top = rows[day]["2 hours"]["progress"], rows[day]["4 hours"]["progress"], rows[day]["12 hours"]["progress"]
            rows[day]["ratios"] = {"12h_over_2h": round(top / base2, 2), "12h_over_4h": round(top / base4, 2), "8h_over_4h": round(rows[day]["8 hours"]["progress"] / base4, 2),
                                   "max_spender_over_2h": round(rows[day]["max spender"]["progress"] / base2, 3)}
        out[label] = {"by_day": rows, "first_day_anyone_at_max_nexus": first_max(variant, players, table), "styles": runs[0]["styles"],
                      "sources_over_sinks_by_nexus": runs[0]["sources_over_sinks_by_nexus"], "protected_players_hit": sum(r["protected_players_hit"] for r in runs)}
    return out


def first_max(rules: Rules, players: int, table: dict) -> dict[str, Any]:
    run = population(rules, min(players, 100), 120, 7, table)
    out = {}
    for style in ("2 hours", "4 hours", "12 hours"):
        out[style] = next((day for day in sorted(run["marks"]) if run["marks"][day][style]["nexus_max"] >= rules.c["max_level"]), None)
    out["checked_on_days"] = sorted(run["marks"])
    return out


# --- the two citadels (D-051) -------------------------------------------------------

def citadels(rules: Rules, level: int = 9) -> dict[str, Any]:
    """A War Voice (attack) and a Ward Voice (defense) of the same size, inside the bonus pool with the notes and a commander.
    Each cell: the smallest even-mix march, as a percent of an equal garrison, that breaches with survivors."""
    notes = {b["id"]: b for b in rules.c["boosts"]}
    war, ward = notes["war_note"]["attack_bp"], notes["ward_note"]["defense_bp"]
    march = rules.supply_limit(level)
    home = fights.mixed(rules, level, march)

    def need(attack_bp: int, defense_bp: int) -> int:
        return next((p for p in range(60, 400, 2) if _alive(rules.battle(fights.mixed(rules, level, march * p // 100), level, home, level, note_bp=attack_bp, ward_bp=defense_bp))), 400)
    out = {"level": level, "notes_only": need(war, ward), "by_voice_bp": []}
    for voice in (500, 1000, 1500, 2000):
        out["by_voice_bp"].append({"voice_bp": voice, "war_holder_attacks_plain": need(war + voice, ward), "plain_attacks_ward_holder": need(war, ward + voice),
                                   "war_holder_attacks_ward_holder": need(war + voice, ward + voice),
                                   "pool_keeps_of_war_voice_bp": rules.pool(war + voice) - rules.pool(war), "pool_keeps_of_ward_voice_bp": rules.pool(ward + voice) - rules.pool(ward)})
    return out


# --- the Rift -----------------------------------------------------------------------

def rift(rules: Rules) -> dict[str, Any]:
    """How much harder than written each lane stage can be and still be cleared by its reference layout, built by the
    battle screen's own autoplay, in the reference model of the sim (tools/wave_pressure.playthrough): by how much the
    aliens' HP and shields are multiplied, and by how much every tower's damage is. Then how deep that goes."""
    import config_tool
    import wave_pressure
    data = config_tool.load_balance()

    def clears(stage: dict, difficulty_bp: int, tower_bp: int) -> bool:
        changed = copy.deepcopy(data)
        for enemy in changed["enemies"]["enemies"]:
            enemy["hp_x100"] = enemy["hp_x100"] * difficulty_bp // FULL
            enemy["shield_x100"] = enemy["shield_x100"] * difficulty_bp // FULL
        for tower in changed["towers"]["towers"]:
            tower["damage_x100"] = tower["damage_x100"] * tower_bp // FULL
        return wave_pressure.playthrough(changed, stage)[0].outcome == "cleared"

    stages = {s["id"]: s for s in data["stages"]["stages"]}
    r = rules.c["rift"]
    bonuses = (FULL, 10800, 11400, 13000, 16000)
    holds: dict[str, dict[int, int]] = {}
    for stage_id in dict.fromkeys(r["stages"] + [r["boss_stage"]]):
        holds[stage_id] = {}
        for bonus in bonuses:
            low, high = FULL, 4 * FULL
            if not clears(stages[stage_id], low, bonus):
                holds[stage_id][bonus] = 0
                continue
            while high - low > 200:
                mid = (low + high) // 2
                low, high = (mid, high) if clears(stages[stage_id], mid, bonus) else (low, mid)
            holds[stage_id][bonus] = low

    def stage_of(level: int) -> str:
        return r["boss_stage"] if level % r["boss_every"] == 0 else r["stages"][(level - 1) % len(r["stages"])]

    def depth(bonus: int, difficulty) -> int:
        level = 0
        while level < 400 and difficulty(level + 1) <= holds[stage_of(level + 1)][bonus]:
            level += 1
        return level
    as_configured = lambda level: grow(FULL, r["difficulty_growth_bp"], level - 1)  # noqa: E731
    curves = {"as configured (x%.2f a level)" % (r["difficulty_growth_bp"] / FULL): as_configured}
    for step in (100, 200, 300):
        curves["+%d%% of level 1 a level" % (step // 100)] = (lambda s: lambda level: FULL + s * (level - 1))(step)
    return {"stage_holds_difficulty_bp_by_tower_bonus_bp": holds,
            "deepest_level_by_tower_bonus_bp": {label: {bonus: depth(bonus, curve) for bonus in bonuses} for label, curve in curves.items()},
            "commander_max_passive_bp": max(c["passive"]["max_bp"] for c in rules.c["commanders"]["list"]),
            "note": "the layout and build order are the stage's reference ones; a player who places better goes further, by how much is not measured"}


# --- the build prompt's targets -------------------------------------------------------

def targets(rules: Rules, players: int = 200, seeds: int = 2, steps: int = 3) -> list[dict[str, Any]]:
    """Each fairness target that can be checked offline: {"target", "passes", "measured", "how"}."""
    out = []
    gap = fights.strength_gap(rules)
    raw = [row["raw_percent"] for row in gap]
    out.append({"target": "Strength gap", "passes": min(raw) >= 20 and max(raw) <= 35 and max(row["after_percent"] for row in gap) < 20,
                "measured": f"raw {min(raw)}% to {max(raw)}%, after the underdog bonus at most {max(row['after_percent'] for row in gap)}%", "how": "exact; raw = towers plus a full march at home"})
    under = fights.underdog(rules, steps, gaps=(3, 5), sample=40)
    for levels, floor in ((3, 0.6), (5, 0.35)):
        rows = [row for row in under if row["their_level"] - row["level"] == levels]
        worst = min(row["fitting_army_breaches"] for row in rows)
        out.append({"target": f"Underdog, {levels} levels", "passes": worst >= floor, "measured": f"{worst:.0%} of rival bases at worst, over attacker levels {[row['level'] for row in rows]}",
                    "how": f"{sum(row['bases'] for row in rows)} computer rivals' bases; real players' bases will be stronger"})
    raids = raid_economy(rules, steps)
    won = [row for row in raids if row["even"].get("wins")]
    unwinnable = [row["level"] for row in raids if not row["even"].get("wins")]
    note = f"; no army tried wins at all at levels {unwinnable}" if unwinnable else ""
    ratio = min((row["even"]["loot_over_cost"] for row in won), default=0)
    out.append({"target": "Raiding pays", "passes": ratio >= 5 and not unwinnable, "measured": f"loot is {ratio} times healing and retraining at worst, levels {[row['level'] for row in won]}{note}",
                "how": "the best single army against 60 rival bases a level"})
    heal = max((row["even"]["heal_minutes"] for row in won), default=0)
    out.append({"target": "Attacker recovery", "passes": heal <= 15 and bool(won), "measured": f"{heal} minutes to heal at worst", "how": "the same raids; before the Hospital's and Barracks' own speed"})
    farm = [row["farming_share_of_even_loot_per_hour"] for row in raids if "farming_share_of_even_loot_per_hour" in row]
    out.append({"target": "Farming weaker players", "passes": bool(farm) and max(farm) <= 0.25, "measured": f"{max(farm):.0%} of even-level loot per hour at worst" if farm else "no case",
                "how": "first hit on a rival 5 levels below, the best case for the farmer"})
    table = thresholds(rules)
    world = marathon(rules, players, seeds, table)["as configured"]
    day60 = world["by_day"][60]
    out.append({"target": "Marathon progress", "passes": day60["ratios"]["12h_over_2h"] <= 1.5, "measured": f"12 hours has {day60['ratios']['12h_over_2h']} times the 2-hour player's progress at day 60", "how": f"population model, {players} players, {seeds} seeds"})
    out.append({"target": "Paid progress", "passes": day60["ratios"]["max_spender_over_2h"] <= 1.15, "measured": f"max spender has {day60['ratios']['max_spender_over_2h']} times the 2-hour player's progress at day 60",
                "how": "population model; the store isn't built, so the pass and packs are the build prompt's description of them"})
    first = world["first_day_anyone_at_max_nexus"]
    out.append({"target": "Level pace", "passes": first["12 hours"] is None or first["12 hours"] > 70, "measured": f"first at Nexus {rules.c['max_level']}: 12 hours on day {first['12 hours']}, 4 hours on day {first['4 hours']}, 2 hours on day {first['2 hours']} (looked on days {first['checked_on_days']})",
                "how": "population model, 120 days"})
    ratios = world["sources_over_sinks_by_nexus"]
    bad = {level: value for level, value in ratios.items() if not 0.9 <= value <= 1.2}
    out.append({"target": "Economy", "passes": not bad, "measured": f"sources over sinks by Nexus level: {ratios}", "how": "population model; what overflows full stores isn't counted as a source"})
    out.append({"target": "New players", "passes": world["protected_players_hit"] == 0, "measured": f"{world['protected_players_hit']} raids landed on protected players", "how": "population model; the game's own rule is tested in client/empire/empire_tests.gd"})
    return out


NOT_TESTABLE = {
    "Casual pace": "dropped by the owner (D-049): a 30-minute player may fall behind; the gap is reported, not gated",
    "Earned speed-ups": "waits for speed-ups: the empire rules have none yet",
    "Pass access": "waits for Gems and the season pass",
    "Paid raid power": "waits for the store; today nothing a player can buy exists, and no fight input comes from spending",
    "Vengeance rally": "waits for rallies (guild attacks are after the first version)",
    "Tower variety": "waits for player-made base layouts; today every base's towers come from its level",
    "PvE pace": "waits for the story acts",
    "Secured resources": "a property of the game's code, not of numbers: tested in client/empire/empire_tests.gd, and the model's loot formula never reads the secured amount",
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("what", choices=["economy", "raids", "population", "marathon", "citadels", "rift", "targets", "thresholds"])
    parser.add_argument("--players", type=int, default=280)
    parser.add_argument("--days", type=int, default=60)
    parser.add_argument("--seeds", type=int, default=3)
    parser.add_argument("--set", action="append", default=[])
    parser.add_argument("--build-time", type=float, default=1.0)
    parser.add_argument("--cost", type=float, default=1.0)
    args = parser.parse_args()
    rules = scaled(with_changes(args.set), args.build_time, args.cost)
    if args.what == "economy":
        out: Any = economy(rules)
    elif args.what == "raids":
        out = raid_economy(rules)
    elif args.what == "population":
        out = population(rules, args.players, args.days)
    elif args.what == "marathon":
        out = marathon(rules, args.players, args.seeds)
    elif args.what == "citadels":
        out = citadels(rules)
    elif args.what == "rift":
        out = rift(rules)
    elif args.what == "thresholds":
        out = {str(k): v for k, v in thresholds(rules).items()}
    else:
        out = targets(rules, args.players, args.seeds)
        for row in out:
            print(("PASS  " if row["passes"] else "FAIL  ") + row["target"] + ": " + row["measured"] + "  [" + row["how"] + "]")
        for name, why in NOT_TESTABLE.items():
            print("--    " + name + ": " + why)
        return 0 if all(row["passes"] for row in out) else 1
    print(json.dumps(out, indent=1, default=str))
    return 0


if __name__ == "__main__":
    sys.exit(main())
