"""An independent model of the empire game's rules, for the balance tools.

It reads the same config as the game (config/balance/empire.json, raids.json,
counters.json, enemies.json) and repeats the integer math of
client/empire/fight.gd and the parts of client/empire/empire.gd that decide a
battle and the economy. tools/empire_balance_cases.gd runs the same cases in
the real GDScript, and tools/tests/test_empire_balance.py fails unless both
agree to the last integer. Nothing here is a second source of numbers: every
number comes from config.
"""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parents[1]
FULL = 10000
HOUR = 3600
DAY = 86400


def tdiv(a: int, b: int) -> int:
    """Integer division that drops the fraction, as GDScript does (Python's // rounds down)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def clamp(value: int, low: int, high: int) -> int:
    return max(low, min(value, high))


def grow(base: int, growth_bp: int, steps: int) -> int:
    value = base * 1000
    for _ in range(max(steps, 0)):
        value = value * growth_bp // FULL
    return value // 1000


class Rules:
    """The config, with the lookups the game builds in empire.gd's _configure."""

    def __init__(self, balance_dir: Path | None = None, empire: dict[str, Any] | None = None):
        folder = balance_dir or REPO / "config" / "balance"
        load = lambda name: json.loads((folder / f"{name}.json").read_text(encoding="utf-8"))
        self.c: dict[str, Any] = empire if empire is not None else load("empire")
        raids, counters, enemies = load("raids"), load("counters"), load("enemies")
        self.supply = raids["supply"]
        ratings = raids["ratings_bp"]
        classes = {e["id"]: e["class"] for e in enemies["enemies"]}
        raid_units = {u["id"]: u for u in raids["units"]}
        self.units: dict[str, dict[str, Any]] = {}
        for unit in self.c["units"]:
            raid = raid_units[unit["id"]]
            self.units[unit["id"]] = dict(unit, **{"class": classes[raid["alien"]], "supply": unit.get("supply", raid["supply"]), "siege_bp": raid["structure_bp"], "max_per_army": raid["max_per_army"]})
        self.unit_ids = list(self.units)
        self.unit_rows = {a: {b: ratings[word] for b, word in row.items()} for a, row in self.c["versus"].items()}
        self.flat_row = {a: FULL for a in self.c["versus"]}
        self.tower_rows = {t: {b: (0 if cell["rating"] == "cant_hit" else ratings[cell["rating"]]) for b, cell in row.items()} for t, row in counters["counters"].items()}
        self.buildings = {b["id"]: b for b in self.c["buildings"]}
        self.fight = self.c["fight"]

    # --- armies ---------------------------------------------------------------

    def supply_limit(self, level: int) -> int:
        return self.supply["base"] + self.supply["per_nexus_level"] * level

    def supply_of(self, army: dict[str, int]) -> int:
        return sum(n * self.units[u]["supply"] for u, n in army.items())

    def cost_of_army(self, army: dict[str, int], level: int = 1) -> int:
        """Alloy and Energy together, one for one (the game has no exchange rate: provisional), for a colony of a Nexus level."""
        growth, early = self.c["army"].get("cost_growth_bp", FULL), self.c["army"].get("early_cost_bp", [])

        def one(base: int) -> int:
            cost = grow(base, growth, level - 1)
            return max(cost * early[level - 1] // FULL, 1) if level <= len(early) else cost
        return sum(n * sum(one(v) for v in self.units[u]["cost"].values()) for u, n in army.items())

    def train_s(self, army: dict[str, int]) -> int:
        return sum(n * self.units[u]["train_s"] for u, n in army.items())

    def carry_of(self, army: dict[str, int], level: int) -> int:
        return grow(sum(n * self.units[u]["load"] for u, n in army.items()), self.c["growth"]["load_bp"], level - 1)

    def pool(self, bonus_bp: int) -> int:
        m = self.c["modifiers"]
        full = min(bonus_bp, m["pool_full_bp"])
        return full + (clamp(bonus_bp, m["pool_full_bp"], m["pool_half_until_bp"]) - m["pool_full_bp"]) // 2

    # --- stacks ---------------------------------------------------------------

    def unit_stack(self, unit_id: str, count: int, attack_bp: int = FULL, hp_bp: int = FULL, level: int = 1) -> dict[str, Any]:
        """Units grow with their owner's Nexus level, as towers do."""
        unit = self.units[unit_id]
        growth = self.c["base_defense"]["level_growth_bp"]
        return {"id": unit_id, "kind": "unit", "class": unit["class"], "count": count, "hp_x100": grow(unit["hp_x100"], growth, level - 1) * hp_bp // FULL,
                "attack_x100": grow(unit["attack_x100"], growth, level - 1) * attack_bp // FULL, "threat_bp": unit["threat_bp"], "siege_bp": unit["siege_bp"],
                "row": self.unit_rows[unit["class"]]}

    def towers_of(self, level: int, order: list[str] | None = None) -> dict[str, int]:
        d = self.c["base_defense"]
        order = order or d["order"]
        if "levels_per_tower" in d:
            count = d["towers_at_level_1"] + (level - 1) // d["levels_per_tower"]
        else:
            count = d["towers_at_level_1"] + d["towers_per_level"] * (level - 1)
        count = min(count, d["slots"] + level // d["nexus_levels_per_slot"])
        out: dict[str, int] = {}
        for i in range(count):
            out[order[i % len(order)]] = out.get(order[i % len(order)], 0) + 1
        return out

    def tower_stacks(self, level: int, towers: dict[str, int], bonus_bp: int = FULL) -> list[dict[str, Any]]:
        d, f = self.c["base_defense"], self.fight
        out = []
        for tower, count in towers.items():
            out.append({"id": tower, "kind": "tower", "class": "tower", "count": count,
                        "hp_x100": grow(d["tower_hp_x100"], d["level_growth_bp"], level - 1) * bonus_bp // FULL,
                        "attack_x100": grow(d["tower_attack_x100"][tower], d["level_growth_bp"], level - 1) * bonus_bp // FULL,
                        "threat_bp": f["tower_threat_bp"], "siege_bp": FULL, "row": self.tower_rows[tower]})
        for part in ("wall", "core"):
            out.append({"id": part, "kind": part, "class": part, "count": 1, "hp_x100": grow(d[part + "_hp_x100"], d["level_growth_bp"], level - 1),
                        "attack_x100": 0, "threat_bp": f[part + "_threat_bp"], "siege_bp": FULL, "row": self.flat_row})
        return out

    # --- a whole battle, as empire.gd's _battle sets it up ----------------------

    def battle(self, army: dict[str, int], level: int, garrison: dict[str, int], their_level: int, *, base: bool = True, towers: list[str] | None = None,
               note_bp: int = 0, commander: tuple[str, int] | None = None, revenge: bool = False, ward_bp: int = 0, hits_taken: int = 0,
               reinforcements: dict[str, int] | None = None) -> dict[str, Any]:
        """One attack. commander is (class it boosts, its passive in bp). Returns the resolver's result with
        both sides' stacks, what fell, and the wounded shares."""
        m = self.c["modifiers"]
        extra = m["revenge_damage_bp"] if revenge else 0
        underdog = clamp((their_level - level) * m["underdog_per_level_bp"], 0, m["underdog_max_bp"]) if base else 0
        attack_mod = min(underdog + extra, m["attacker_max_bp"])
        attackers = []
        for unit, count in army.items():
            if count <= 0:
                continue
            passive = commander[1] if commander and commander[0] == self.units[unit]["class"] else 0
            bonus = self.pool(note_bp + passive)
            attackers.append(self.unit_stack(unit, count, (FULL + bonus) * (FULL + attack_mod) // FULL, FULL + underdog, level))
        dig_in = min(hits_taken * m["dig_in_per_hit_bp"], m["dig_in_max_bp"]) if base else 0
        stand = (FULL + (self.pool(ward_bp) if base else 0)) * (FULL + dig_in) // FULL
        defenders = []
        for group in (garrison, reinforcements or {}):
            for unit, count in group.items():
                if count > 0:
                    defenders.append(self.unit_stack(unit, count, stand, FULL, their_level))
        if base:
            defenders += self.tower_stacks(their_level, self.towers_of(their_level, towers), stand)
        strength_a, strength_d = strength(attackers), max(strength(defenders), 1)
        result = resolve(self.fight, attackers, defenders)
        share = self.fight["defender_wounded_bp"]
        wounded_bp = clamp(share["even"] + tdiv(share["slope"] * (min(strength_a * FULL // strength_d, 100000) - FULL), FULL), share["min"], share["max"])
        fallen = {s["id"]: s["count"] - s["left"] for s in attackers if s["left"] < s["count"]}
        their_fallen: dict[str, int] = {}
        for s in defenders:
            if s["kind"] == "unit" and s["left"] < s["count"]:
                their_fallen[s["id"]] = their_fallen.get(s["id"], 0) + s["count"] - s["left"]
        survivors = {u: n - fallen.get(u, 0) for u, n in army.items() if n - fallen.get(u, 0) > 0}
        result.update({"attackers": attackers, "defenders": defenders, "fallen": fallen, "their_fallen": their_fallen, "survivors": survivors,
                       "wounded": wounded_of(fallen, self.fight["attacker_wounded_bp"]), "their_wounded": wounded_of(their_fallen, wounded_bp),
                       "their_wounded_bp": wounded_bp, "strength": (strength_a, strength_d)})
        return result

    def loss_cost(self, fallen: dict[str, int], wounded: dict[str, int], level: int = 1) -> int:
        """What it costs a colony of a level to be whole again: heal the wounded, retrain the dead."""
        dead = {u: n - wounded.get(u, 0) for u, n in fallen.items()}
        return self.cost_of_army(dead, level) + self.cost_of_army(wounded, level) * self.fight["heal_cost_bp"] // FULL

    def recovery_s(self, fallen: dict[str, int], wounded: dict[str, int]) -> tuple[int, int]:
        """(seconds to heal the wounded, seconds to retrain the dead), before any building's speed-up."""
        dead = {u: n - wounded.get(u, 0) for u, n in fallen.items()}
        return self.train_s(wounded) * self.fight["heal_time_bp"] // FULL, self.train_s(dead)

    def loot_share_bp(self, level: int, their_level: int, breach: str, *, revenge: bool = False, hits_before: int = 0) -> int:
        """The share of a colony's unsecured resources a win takes, before carry capacity (empire.gd's _loot)."""
        m, gap = self.c["modifiers"], their_level - level
        share = FULL + clamp(gap * m["loot_up_per_level_bp"], 0, m["loot_up_max_bp"])
        if -gap > m["loot_down_free_levels"]:
            share = max(FULL - (-gap - m["loot_down_free_levels"]) * m["loot_down_per_level_bp"], m["loot_min_bp"])
        if revenge:
            share = share * (FULL + m["loot_revenge_bp"]) // FULL
        if -gap >= self.c["fairness"]["stronger_by_levels"]:
            repeat = m["repeat_loot_bp"]
            share = share * repeat[min(hits_before, len(repeat) - 1)] // FULL
        share = min(share, FULL + m["loot_bonus_max_bp"])
        return share * self.fight["breach"][breach]["loot_bp"] // FULL

    def carry_cut_bp(self, level: int, their_level: int, hits_before: int = 0) -> int:
        """Hitting down and hitting again shrink what an army may carry, as they shrink the share (empire.gd's _loot)."""
        m, gap = self.c["modifiers"], their_level - level
        cut = FULL
        if -gap > m["loot_down_free_levels"]:
            cut = max(FULL - (-gap - m["loot_down_free_levels"]) * m["loot_down_per_level_bp"], m["loot_min_bp"])
        if -gap >= self.c["fairness"]["stronger_by_levels"]:
            repeat = m["repeat_loot_bp"]
            cut = cut * repeat[min(hits_before, len(repeat) - 1)] // FULL
        return cut

    # --- economy --------------------------------------------------------------

    def building_cost(self, kind: str, level: int) -> dict[str, int]:
        g = self.c["growth"]
        out = {}
        for res, base in self.buildings[kind]["cost"].items():
            cost = grow(base, g["cost_bp"], level - 1)
            if kind == "command_nexus":
                cost = cost * g["nexus_multiplier_bp"] // FULL
            early = g.get("early_cost_bp", [])
            if level <= len(early):
                cost = cost * early[level - 1] // FULL
            if cost > 0:
                out[res] = cost
        return out

    def building_s(self, kind: str, level: int) -> int:
        g = self.c["growth"]
        s = grow(self.buildings[kind]["build_s"], g["build_time_bp"], level - 1)
        if kind == "command_nexus":
            s = s * g["nexus_multiplier_bp"] // FULL
        early = g["early_time_bp"]
        if level <= len(early):
            s = s * early[level - 1] // FULL
        return max(s, 5)

    def per_hour(self, res: str, level: int) -> int:
        return grow(self.c["economy"][res + "_per_hour"], self.c["growth"]["production_bp"], level - 1) if level > 0 else 0

    def storage(self, res: str, warehouse: int, nexus: int) -> int:
        cap = grow(self.c["economy"]["storage"], self.c["growth"]["storage_bp"], max(warehouse, 1) - 1)
        return max(cap, self.building_cost("command_nexus", min(nexus + 1, self.c["max_level"])).get(res, 0))

    def secured(self, warehouse: int) -> int:
        return grow(self.c["economy"]["secured"], self.c["growth"]["secured_bp"], warehouse - 1) if warehouse > 0 else 0

    def beds(self, hospital: int) -> int:
        return grow(self.c["economy"]["hospital_beds"], self.c["growth"]["beds_bp"], hospital - 1) if hospital > 0 else 10

    def army_limit(self, nexus: int, barracks: int, factory: int, airfield: int) -> int:
        a = self.c["army"]
        return a["limit_supply"] + a["limit_supply_per_barracks_level"] * (barracks + factory + airfield) + a["limit_supply_per_nexus_level"] * nexus

    def shelter_limit(self, nexus: int) -> int:
        a = self.c["army"]
        return a["shelter_supply"] + a["shelter_supply_per_nexus_level"] * nexus

    def rival_garrison_supply(self, level: int, mustering: bool = False) -> int:
        r = self.c["rivals"]
        keep = r["garrison_supply"] + r["garrison_supply_per_level"] * (level - 1)
        return keep * r.get("muster_bp", FULL) // FULL if mustering else keep

    def rival_garrison(self, level: int, mix: dict[str, int], mustering: bool = False) -> dict[str, int]:
        keep = self.rival_garrison_supply(level, mustering)
        return {u: max(keep * share // 100 // self.units[u]["supply"], 1) for u, share in mix.items()}

    def unlocked_units(self, nexus: int) -> list[str]:
        """Units a colony whose buildings all sit at its Nexus level can train."""
        return [u for u, unit in self.units.items() if not unit.get("retired") and self.buildings[unit["building"]]["unlock_nexus"] <= nexus and unit["building_level"] <= nexus]


def wounded_of(fallen: dict[str, int], share_bp: int) -> dict[str, int]:
    out = {u: (n * share_bp + FULL // 2) // FULL for u, n in fallen.items()}
    return {u: n for u, n in out.items() if n > 0}


def isqrt(n: int) -> int:
    if n <= 0:
        return 0
    x, y = n, (n + 1) // 2
    while y < x:
        x, y = y, (y + n // y) // 2
    return x


def strength(stacks: list[dict[str, Any]]) -> int:
    hp = attack = 0
    for s in stacks:
        if s["kind"] in ("unit", "tower"):
            hp += s["count"] * s["hp_x100"] // 100
            attack += s["count"] * s["attack_x100"] // 100
    return isqrt(hp * attack)


def resolve(rules: dict[str, Any], attackers: list[dict[str, Any]], defenders: list[dict[str, Any]]) -> dict[str, Any]:
    """fight.gd's resolve, without its reasons. Fills "hp", "left" and "dealt" in each stack."""
    for s in attackers + defenders:
        s["hp"] = s["count"] * s["hp_x100"]
        s["left"] = s["count"]
        s["dealt"] = 0
        s["taken_from"] = {}
    structure0 = sum(s["hp"] for s in defenders if s["kind"] != "unit")
    has_base = structure0 > 0
    core = next((s for s in defenders if s["kind"] == "core"), None)
    siege_focus = rules["siege_focus_bp"]
    rounds = 0
    while rounds < rules["max_rounds"]:
        if not any(s["hp"] > 0 for s in attackers):
            break
        if (core["hp"] <= 0 if core is not None else False) if has_base else not any(s["hp"] > 0 for s in defenders):
            break
        rounds += 1
        walls_up = any(s["kind"] == "wall" and s["hp"] > 0 for s in defenders)
        hits: list[tuple[dict, dict, int]] = []
        for shooters, targets, walls in ((attackers, defenders, walls_up), (defenders, attackers, False)):
            for shooter in shooters:
                if shooter["hp"] <= 0 or shooter["attack_x100"] == 0:
                    continue
                row, siege, flies = shooter["row"], shooter["siege_bp"], shooter["class"] == "air"
                weights = []
                for t in targets:
                    w = 0
                    if t["hp"] > 0:
                        w = max(t["hp"] * t["threat_bp"] // FULL, 1)
                        if t["kind"] == "unit":
                            rating = row[t["class"]]
                            w = w * rating // FULL * rating // FULL
                        elif walls and t["kind"] != "wall" and not flies:
                            w = 0
                        elif siege > FULL:
                            w = w * siege_focus // FULL
                    weights.append(w)
                total = sum(weights)
                if total <= 0:
                    continue
                power = shooter["left"] * shooter["attack_x100"]
                for t, w in zip(targets, weights):
                    if w == 0:
                        continue
                    fired = power * (w * FULL // total) // FULL
                    rating = row[t["class"]] if t["kind"] == "unit" else siege
                    if fired * rating >= FULL:
                        hits.append((shooter, t, fired * rating // FULL))
        if not hits:
            break
        for shooter, t, damage in hits:
            damage = min(damage, t["hp"])
            t["hp"] -= damage
            shooter["dealt"] += damage
            t["taken_from"][shooter["kind"]] = t["taken_from"].get(shooter["kind"], 0) + damage
        for s in attackers + defenders:
            s["left"] = (s["hp"] + s["hp_x100"] - 1) // s["hp_x100"]
    damage_bp, breach = 0, "none"
    if has_base:
        damage_bp = (structure0 - sum(s["hp"] for s in defenders if s["kind"] != "unit")) * FULL // structure0
        if not any(s["hp"] > 0 for s in attackers):
            pass  # a breach needs a survivor: nobody is left to hold what they broke
        elif core is not None and core["hp"] <= 0:
            breach, damage_bp = "total", FULL
        elif damage_bp >= rules["breach"]["major"]["damage_bp"]:
            breach = "major"
        elif damage_bp >= rules["breach"]["partial"]["damage_bp"]:
            breach = "partial"
    elif not any(s["hp"] > 0 for s in defenders) and any(s["hp"] > 0 for s in attackers):
        breach = "total"
    return {"won": breach != "none", "breach": breach, "base_damage_bp": damage_bp, "rounds": rounds}
