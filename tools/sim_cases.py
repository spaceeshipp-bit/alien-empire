"""Battles for checking the C++ sim core: conversion, generation and shrinking.

A Case is a battle in the units the core takes (ticks, config indices), built
either from a JSON battle spec and config bundle, the way sim/core/sim_config.gd
and battle_spec.gd read them, or by the seeded generator below. The same Case
feeds sim/native/tests/core_check.cpp (driver_lines) and the reference model
(tools/reference/sim_model.py).

The generator draws each case from (seed, index) alone, so any one case can be
rebuilt without the others: check_sim_native.py --fuzz-seed S --fuzz-case I.
"""
from __future__ import annotations

import dataclasses
import math
import random
from dataclasses import dataclass

MAX_SEED = 2**53 - 1
MS_PER_TICK = 50
# The limits sim/core/battle_spec.gd and sim_config.gd enforce. Valid cases stay
# inside them; the core must accept every such battle.
MAX_COORD_MT = 1_000_000
MAX_BATTLE_MS = 3_600_000
MAX_GROUP_COUNT = 500
MAX_STAT = 1_000_000_000
# The core's own limits (sim/native/src/core/battle.cpp), past which it must refuse.
CORE_MAX_TICKS = 72_000
CORE_MAX_FIRST_TICK = 2 * CORE_MAX_TICKS
SEQ_MASK = (1 << 20) - 1
CORE_MAX_MULT_BP = 100_000
CORE_MAX_SCALE_BP = 1_000_000
CORE_MAX_TILE = 999
CORE_MAX_LEVEL = 10
CORE_MAX_RELEASE = 100
CORE_MAX_UNITS = 1000

CLASSES = ("swarm", "armored", "shielded", "air", "cloaked", "titan")
# Abilities this sim version runs (D-034, D-041).
SUPPORTED_TOWER_ABILITIES = frozenset({"slow", "reveal", "mark"})
SUPPORTED_ENEMY_ABILITIES = frozenset({"spawn_on_death"})
KINDS = {"place": 1, "upgrade": 2, "sell": 3, "call_wave": 4, "retarget": 5, "deploy": 6, "ability": 7}
ABILITIES = {"orbital_strike": 1, "emp_pulse": 2, "rally": 3}
TARGETING = {"first": 0, "strongest": 1, "weakest": 2, "fastest": 3}


@dataclass(frozen=True)
class Enemy:
    hp_x100: int
    armor: int
    shield_x100: int
    speed_mtps: int
    air: bool
    leak_lives: int
    class_index: int = 0
    kill_credits_x100: int = 0
    release_index: int = -1  # spawn_on_death: the alien it releases, or -1
    release_count: int = 0
    supported: bool = True


@dataclass(frozen=True)
class Tower:
    """A tower type with its config lookups resolved, as sim/core/battle.gd hands it over."""
    cost_credits: int
    damage_x100: int
    shots_per_s_x100: int
    range_mt: int
    splash_mt: int
    shield_mult_bp: int
    pierce_bp: int
    rating_bp: tuple[int, ...]  # one per class, in CLASSES order
    unrevealed_bp: int
    supported: bool = True
    targeting: int = 0  # the rule it starts with, an index in TARGETING
    slow_bp: int = 0  # slow: 0 for none
    slow_ticks: int = 0
    reveals: bool = False
    marks: bool = False


@dataclass(frozen=True)
class Upgrades:
    max_level: int = 4
    first_upgrade_cost_bp: int = 8000
    cost_growth_bp: int = 15000
    damage_growth_bp: int = 14500
    range_step_bp: int = 500
    sell_refund_bp: int = 7000


@dataclass(frozen=True)
class Rules:
    armor_constant: int = 100
    max_reduction_bp: int = 6000
    min_damage_x100: int = 100
    regen_per_second_x100: int = 1500
    regen_delay_ticks: int = 60
    retarget_ticks: int = 5
    slow_max_bp: int = 4000
    reveal_ticks: int = 60
    mark_bp: int = 1000


@dataclass(frozen=True)
class Command:
    tick: int
    kind: int  # KINDS
    tower_index: int  # place only; -1 otherwise
    col: int
    row: int
    rule: int = -1  # retarget only: an index in TARGETING
    unit_index: int = -1  # deploy only
    lane_index: int = -1  # deploy only


@dataclass(frozen=True)
class Lane:
    ground: tuple[tuple[int, int], ...]
    air: tuple[tuple[int, int], ...] = ()  # empty: no air route


@dataclass(frozen=True)
class Group:
    enemy_index: int
    lane_index: int
    count: int
    first_tick: int
    interval_ticks: int
    jitter_ticks: int
    hp_bp: int = 10000
    credits_bp: int = 10000
    wave_index: int = 0


@dataclass(frozen=True)
class Unit:
    """A raid unit type, with its PvP multipliers applied (D-045)."""
    hp_x100: int
    armor: int
    shield_x100: int
    speed_mtps: int
    air: bool
    class_index: int
    supply: int
    max_count: int  # 0: only supply limits it
    damage_x100: int
    attacks_per_s_x100: int
    range_mt: int
    structure_bp: int
    siege: bool
    aura_radius_mt: int = 0
    aura_shield_x100: int = 0
    disable_reach_mt: int = 0
    disable_ticks: int = 0


@dataclass(frozen=True)
class RaidRules:
    versus_bp: tuple[tuple[int, ...], ...]  # [shooter's class][target's class]
    tower_hp_x100: tuple[int, ...]  # by tower type
    tower_hp_growth_bp: int
    wall_hp_x100: int
    wall_hold_ticks: int
    garrison_interval_ticks: int


@dataclass(frozen=True)
class BaseTower:
    tower_index: int
    col: int
    row: int
    level: int
    targeting: int


@dataclass(frozen=True)
class Raid:
    units: tuple[Unit, ...]
    rules: RaidRules
    core_col: int
    core_row: int
    core_hp_x100: int
    towers: tuple[BaseTower, ...]
    walls: tuple[tuple[int, int], ...]  # (lane, mt along its ground path)
    garrison: tuple[int, ...]  # unit types, in the order they leave the Core
    army: tuple[int, ...]  # how many of each unit type
    supply_limit: int


@dataclass(frozen=True)
class Ability:
    kind: int = 0  # ABILITIES, or 0 for none
    cooldown_ticks: int = 1
    radius_mt: int = 0
    damage_x100: int = 0
    duration_ticks: int = 0
    rate_bp: int = 0


@dataclass(frozen=True)
class Rift:
    """A Rift level's difficulty and what the commander brings (D-054)."""
    tower_bp: tuple[int, ...]  # each tower type's damage share
    difficulty_bp: int = 10000
    ability: Ability = Ability()


@dataclass(frozen=True)
class Case:
    name: str
    config_hash: str
    config_version: int
    enemies: tuple[Enemy, ...]
    battle_id: str
    seed: int
    max_ticks: int
    lanes: tuple[Lane, ...]
    groups: tuple[Group, ...]
    towers: tuple[Tower, ...] = ()
    upgrades: Upgrades = Upgrades()
    rules: Rules = Rules()
    lives: int = 20
    credits: int = 0
    tower_set: tuple[int, ...] = ()
    build_tiles: tuple[tuple[int, int], ...] = ()
    commands: tuple[Command, ...] = ()
    wave_starts: tuple[int, ...] = ()
    call_credits_per_s: int = 0
    call_credits_max: int = 0
    clean_wave_credits: int = 0
    raid: Raid | None = None
    rift: Rift | None = None
    # False for a case built to break one of the core's limits; the core must refuse it.
    valid: bool = True
    profile: str = "spec"
    broken: str = ""  # what an invalid case breaks

    def to_json(self) -> dict:
        return dataclasses.asdict(self)


def ticks(ms: int) -> int:
    return ms // MS_PER_TICK


def bundle_enemies(bundle: dict) -> list[dict]:
    """Enemy types in index order: sorted by id, as sim_config.gd indexes them."""
    return sorted(bundle["data"]["enemies"]["enemies"], key=lambda e: e["id"])


def bundle_towers(bundle: dict) -> list[dict]:
    """Tower types in index order: sorted by id, as sim_config.gd indexes them."""
    return sorted(bundle["data"]["towers"]["towers"], key=lambda t: t["id"])


def resolve_tower(bundle: dict, tower: dict) -> Tower:
    """A tower type with its counter ratings and shield multiplier looked up, the
    way sim/core/battle.gd resolves them for the core."""
    damage = bundle["data"]["damage"]
    row = bundle["data"]["counters"]["counters"].get(tower["id"], {})
    abilities = {a["type"]: a for a in tower["abilities"]}
    slow = abilities.get("slow")
    ratings = tuple(damage["counter_ratings_bp"][row[c]["rating"]] if c in row else 0 for c in CLASSES)
    return Tower(
        tower["cost_credits"], tower["damage_x100"], tower["shots_per_s_x100"], tower["range_mt"], tower["splash_mt"],
        damage["shield_multipliers_bp"].get(tower["damage_type"], 10000), tower["armor_pierce_bp"], ratings,
        row.get("cloaked", {}).get("unrevealed_damage_bp", 0),
        abilities.keys() <= SUPPORTED_TOWER_ABILITIES,
        TARGETING[tower["targeting"]],  # required, as sim_config.gd requires it
        slow["slow_bp"] if slow else 0, ticks(slow["slow_ms"]) if slow else 0, "reveal" in abilities, "mark" in abilities,
    )


def resolve_enemy(enemy: dict, index: dict[str, int]) -> Enemy:
    releases = [a for a in enemy["abilities"] if a["type"] == "spawn_on_death"]
    return Enemy(
        enemy["hp_x100"], enemy["armor"], enemy["shield_x100"], enemy["speed_mtps"], enemy["movement"] == "air",
        enemy["leak_lives"], CLASSES.index(enemy["class"]), enemy["kill_credits_x100"],
        index[releases[0]["enemy"]] if releases else -1, releases[0]["count"] if releases else 0,
        all(a["type"] in SUPPORTED_ENEMY_ABILITIES for a in enemy["abilities"]),
    )


def bundle_rules(bundle: dict) -> tuple[Upgrades, Rules]:
    data = bundle["data"]
    fu = data["towers"]["field_upgrades"]
    damage = data["damage"]
    effects = data["status_effects"]
    regen = effects["shield_regen"]
    if effects["mark"]["stacks"]:
        raise ValueError("this sim version runs only marks that don't stack")  # as sim_config.gd refuses them
    return (
        Upgrades(fu["max_level"], fu["first_upgrade_cost_bp"], fu["cost_growth_bp"], fu["damage_growth_bp"],
                 fu["range_step_bp"], fu["sell_refund_bp"]),
        Rules(damage["armor_constant"], damage["max_reduction_bp"], damage["min_damage_x100"],
              regen["per_second_x100"], ticks(regen["delay_ms"]), ticks(data["towers"]["retarget_ms"]),
              effects["slow"]["max_total_bp"], ticks(effects["reveal"]["linger_ms"]), effects["mark"]["damage_taken_bp"]),
    )


def bundle_units(bundle: dict) -> list[dict]:
    """Raid unit types in index order: sorted by id, as sim_config.gd indexes them."""
    return sorted(bundle["data"]["raids"]["units"], key=lambda u: u["id"])


def resolve_unit(bundle: dict, unit: dict) -> Unit:
    alien = next(e for e in bundle["data"]["enemies"]["enemies"] if e["id"] == unit["alien"])
    abilities = {a["type"]: a for a in unit["abilities"]}
    aura, disable = abilities.get("shield_aura"), abilities.get("disable_tower")
    pvp = unit["pvp"]

    def scaled(stat: str, bp: str, least: int) -> int:
        return max(least, min(alien[stat] * pvp[bp] // 10000, MAX_STAT))

    return Unit(
        scaled("hp_x100", "hp_bp", 1), alien["armor"], scaled("shield_x100", "shield_bp", 0), scaled("speed_mtps", "speed_bp", 1),
        alien["movement"] == "air", CLASSES.index(alien["class"]), unit["supply"], unit["max_per_army"], unit["damage_x100"],
        unit["attacks_per_s_x100"], unit["range_mt"], unit["structure_bp"], unit["siege"],
        aura["radius_mt"] if aura else 0, aura["shield_x100"] if aura else 0,
        disable["reach_mt"] if disable else 0, ticks(disable["duration_ms"]) if disable else 0,
    )


def raid_rules(bundle: dict) -> RaidRules:
    part = bundle["data"]["raids"]
    return RaidRules(
        tuple(tuple(part["ratings_bp"][part["versus"][a][b]] for b in CLASSES) for a in CLASSES),
        tuple(part["towers"]["hp_x100"][t["id"]] for t in bundle_towers(bundle)), part["towers"]["hp_growth_bp"],
        part["walls"]["hp_x100"], ticks(part["walls"]["hold_ms"]), ticks(part["garrison_interval_ms"]),
    )


def _raid_from_spec(bundle: dict, spec: dict, name: str) -> Case:
    units = bundle_units(bundle)
    unit_index = {u["id"]: i for i, u in enumerate(units)}
    tower_index = {t["id"]: i for i, t in enumerate(bundle_towers(bundle))}
    base, army = spec["base"], spec["army"]
    lane_ids = [lane["id"] for lane in base["lanes"]]
    supply = bundle["data"]["raids"]["supply"]
    counts = [0] * len(units)
    for entry in army["units"]:
        counts[unit_index[entry["unit"]]] += entry["count"]
    upgrades, rules = bundle_rules(bundle)
    raid = Raid(
        units=tuple(resolve_unit(bundle, u) for u in units), rules=raid_rules(bundle),
        core_col=base["core"][0], core_row=base["core"][1], core_hp_x100=base["core_hp_x100"],
        towers=tuple(BaseTower(tower_index[t["tower"]], *t["tile"], t["level"], TARGETING[t["targeting"]]) for t in base["towers"]),
        walls=tuple((lane_ids.index(w["lane"]), w["at_mt"]) for w in base["walls"]),
        garrison=tuple(unit_index[g["unit"]] for g in base["garrison"] for _ in range(g["count"])),
        army=tuple(counts), supply_limit=supply["base"] + supply["per_nexus_level"] * army["nexus_level"],
    )
    return Case(
        name=name or spec["battle_id"], config_hash=bundle["config_hash"],
        config_version=bundle["data"]["manifest"]["config_version"], enemies=(), battle_id=spec["battle_id"], seed=spec["seed"],
        max_ticks=ticks(spec["max_ms"]),
        lanes=tuple(Lane(tuple(tuple(p) for p in lane["ground"]), tuple(tuple(p) for p in lane["air"])) for lane in base["lanes"]),
        groups=(), towers=tuple(resolve_tower(bundle, t) for t in bundle_towers(bundle)), upgrades=upgrades, rules=rules, lives=1,
        commands=tuple(Command(c["tick"], KINDS[c["type"]], -1, 0, 0, -1, unit_index[c["args"]["unit"]],
                               lane_ids.index(c["args"]["lane"])) for c in spec["commands"]),
        raid=raid,
    )


def _rift_from_spec(spec: dict, tower_index: dict[str, int]) -> Rift | None:
    if "rift" not in spec:
        return None
    r = spec["rift"]
    shares = [10000 + r["all_towers_bp"]] * len(tower_index)
    for tower, bp in r["tower_bonus_bp"].items():
        shares[tower_index[tower]] += bp
    ability = Ability()
    if "ability" in r:
        a = r["ability"]
        ability = Ability(ABILITIES[a["type"]], ticks(a["cooldown_ms"]), a["radius_mt"], a["damage_x100"],
                          ticks(a["duration_ms"]), a["rate_bp"])
    return Rift(tuple(shares), r["difficulty_bp"], ability)


def case_from_spec(bundle: dict, spec: dict, name: str = "") -> Case:
    if spec["mode"] == "raid":
        return _raid_from_spec(bundle, spec, name)
    enemies = bundle_enemies(bundle)
    index = {e["id"]: i for i, e in enumerate(enemies)}
    towers = bundle_towers(bundle)
    tower_index = {t["id"]: i for i, t in enumerate(towers)}
    lane_ids = [lane["id"] for lane in spec["map"]["lanes"]]
    groups = []
    for w, wave in enumerate(spec["waves"]):
        start = ticks(wave["start_ms"])
        for g in wave["groups"]:
            groups.append(Group(
                index[g["enemy"]], lane_ids.index(g["lane"]), g["count"],
                start + ticks(g["offset_ms"]), ticks(g["interval_ms"]), ticks(g["jitter_ms"]),
                wave["hp_bp"], wave["credits_bp"], w,
            ))
    commands = []
    for c in spec["commands"]:
        kind = KINDS[c["type"]]
        if kind == KINDS["call_wave"] and c["args"]:
            raise ValueError("call_wave takes no arguments")  # as battle_spec.gd refuses them
        col, row = c["args"].get("tile", (0, 0)) if kind in (KINDS["call_wave"], KINDS["ability"]) else c["args"]["tile"]
        commands.append(Command(c["tick"], kind, tower_index[c["args"]["tower"]] if kind == 1 else -1, col, row,
                                TARGETING[c["args"]["rule"]] if kind == KINDS["retarget"] else -1))
    upgrades, rules = bundle_rules(bundle)
    return Case(
        name=name or spec["battle_id"],
        config_hash=bundle["config_hash"],
        config_version=bundle["data"]["manifest"]["config_version"],
        enemies=tuple(resolve_enemy(e, index) for e in enemies),
        battle_id=spec["battle_id"],
        seed=spec["seed"],
        max_ticks=ticks(spec["max_ms"]),
        lanes=tuple(
            Lane(tuple(tuple(p) for p in lane["ground"]), tuple(tuple(p) for p in lane.get("air", [])))
            for lane in spec["map"]["lanes"]
        ),
        groups=tuple(groups),
        towers=tuple(resolve_tower(bundle, t) for t in towers),
        upgrades=upgrades,
        rules=rules,
        lives=spec["lives"],
        credits=spec["credits"],
        tower_set=tuple(tower_index[t] for t in spec["towers"]),
        build_tiles=tuple(tuple(t) for t in spec["map"]["build_tiles"]),
        commands=tuple(commands),
        wave_starts=tuple(ticks(w["start_ms"]) for w in spec["waves"]),
        call_credits_per_s=spec["call_credits_per_s"],
        call_credits_max=spec["call_credits_max"],
        clean_wave_credits=spec["clean_wave_credits"],
        rift=_rift_from_spec(spec, tower_index),
    )


def driver_lines(case: Case) -> list[str]:
    """The lines that load a case into core_check.cpp (then send battle_run)."""
    lines = ["battle_begin", f"config {case.config_hash} {case.config_version}"]
    for e in case.enemies:
        lines.append(f"enemy {e.hp_x100} {e.armor} {e.shield_x100} {e.speed_mtps} {int(e.air)} {e.leak_lives} "
                     f"{e.class_index} {e.kill_credits_x100} {e.release_index} {e.release_count} {int(e.supported)}")
    for t in case.towers:
        lines.append(" ".join(str(v) for v in (
            "tower", t.cost_credits, t.damage_x100, t.shots_per_s_x100, t.range_mt, t.splash_mt, t.shield_mult_bp,
            t.pierce_bp, *t.rating_bp, t.unrevealed_bp, t.targeting, t.slow_bp, t.slow_ticks,
            int(t.reveals), int(t.marks), int(t.supported))))
    u, r = case.upgrades, case.rules
    lines.append(f"upgrades {u.max_level} {u.first_upgrade_cost_bp} {u.cost_growth_bp} {u.damage_growth_bp} "
                 f"{u.range_step_bp} {u.sell_refund_bp}")
    lines.append(f"damage {r.armor_constant} {r.max_reduction_bp} {r.min_damage_x100}")
    lines.append(f"effects {r.slow_max_bp} {r.reveal_ticks} {r.mark_bp}")
    lines.append(f"timing {r.regen_per_second_x100} {r.regen_delay_ticks} {r.retarget_ticks}")
    lines.append(f"spec {case.battle_id} {case.seed} {case.max_ticks} {case.lives} {case.credits} "
                 f"{case.call_credits_per_s} {case.call_credits_max} {case.clean_wave_credits}")
    for start in case.wave_starts:
        lines.append(f"wave {start}")
    lines.append(" ".join(["towerset", str(len(case.tower_set)), *(str(i) for i in case.tower_set)]))
    for col, row in case.build_tiles:
        lines.append(f"tile {col} {row}")
    for lane in case.lanes:
        parts = ["lane", str(len(lane.ground))]
        parts += [str(p[0]) for p in lane.ground] + [str(p[1]) for p in lane.ground]
        parts.append(str(len(lane.air)))
        parts += [str(p[0]) for p in lane.air] + [str(p[1]) for p in lane.air]
        lines.append(" ".join(parts))
    for g in case.groups:
        lines.append(f"group {g.enemy_index} {g.lane_index} {g.count} {g.first_tick} {g.interval_ticks} {g.jitter_ticks} "
                     f"{g.hp_bp} {g.credits_bp} {g.wave_index}")
    if case.rift:
        r, a = case.rift, case.rift.ability
        lines.append(" ".join(str(v) for v in ("rift", r.difficulty_bp, *dataclasses.astuple(a), len(r.tower_bp), *r.tower_bp)))
    if case.raid:
        r = case.raid
        for u in r.units:
            lines.append(" ".join(["unit", *(str(int(v)) for v in dataclasses.astuple(u))]))
        rr = r.rules
        lines.append(" ".join(str(v) for v in (
            "raidrules", rr.tower_hp_growth_bp, rr.wall_hp_x100, rr.wall_hold_ticks, rr.garrison_interval_ticks,
            *(bp for row in rr.versus_bp for bp in row), len(rr.tower_hp_x100), *rr.tower_hp_x100)))
        lines.append(f"raid {r.core_col} {r.core_row} {r.core_hp_x100} {r.supply_limit}")
        lines += [f"basetower {t.tower_index} {t.col} {t.row} {t.level} {t.targeting}" for t in r.towers]
        lines += [f"wall {lane} {at}" for lane, at in r.walls]
        lines.append(" ".join(str(v) for v in ("garrison", len(r.garrison), *r.garrison)))
        lines.append(" ".join(str(v) for v in ("army", len(r.army), *r.army)))
    for c in case.commands:
        if c.kind == KINDS["deploy"]:
            lines.append(f"deploy {c.tick} {c.unit_index} {c.lane_index} {c.tower_index}")
            continue
        lines.append(f"command {c.tick} {c.kind} {c.tower_index} {c.col} {c.row} {c.rule}")
    return lines


# ---------------------------------------------------------------------------
# Generation

# Profiles in a fixed cycle, so even a short run covers each kind.
PROFILE_CYCLE = (
    "combat", "typical", "random_config", "edges", "combat",
    "invalid", "random_config", "random_config", "edges", "long", "raid", "raid_config",
)
SPECIAL_SEEDS = (0, 1, 2**31 - 1, 2**32 - 1, 2**32, 2**52, MAX_SEED)
SPECIAL_SPEEDS = (1, 2, 3, 7, 19, 20, 21, 39, 40, 41, 333, 999, 1000, 1001, 12_345, 1_000_000, MAX_STAT)


def _ms(rnd: random.Random, lo: int, hi: int) -> int:
    """A whole number of ticks' worth of ms in [lo, hi] (multiples of 50)."""
    return rnd.randint(lo // MS_PER_TICK, hi // MS_PER_TICK) * MS_PER_TICK


def _seed(rnd: random.Random) -> int:
    return rnd.choice(SPECIAL_SEEDS) if rnd.random() < 0.2 else rnd.randint(0, MAX_SEED)


def _walk(rnd: random.Random, points: int, span: int, start: tuple[int, int] | None = None) -> list[list[int]]:
    """A lane path that wanders, with the odd repeated or collinear point."""
    x, y = start if start else (rnd.randint(0, span), rnd.randint(0, span // 8))
    out = [[x, y]]
    while len(out) < points:
        roll = rnd.random()
        if roll < 0.08:
            out.append(list(out[-1]))  # repeated point: the path drops it
            continue
        if roll < 0.16 and len(out) >= 2:
            (x0, y0), (x1, y1) = out[-2], out[-1]
            nx, ny = x1 + (x1 - x0), y1 + (y1 - y0)  # collinear continuation
        else:
            nx = x + rnd.randint(-span // 4, span // 4)
            ny = y + rnd.randint(-span // 10, span // 3)
        nx = min(max(nx, 0), MAX_COORD_MT)
        ny = min(max(ny, 0), MAX_COORD_MT)
        x, y = nx, ny
        out.append([x, y])
    if all(p == out[0] for p in out):
        out[-1] = [min(out[0][0] + 1, MAX_COORD_MT) if out[0][0] < MAX_COORD_MT else out[0][0] - 1, out[0][1]]
    return out


def _random_abilities(rnd: random.Random) -> list[dict]:
    """None, one or several of a tower's abilities; each may sit on a tower that also shoots."""
    out: list[dict] = []
    if rnd.random() < 0.35:
        out.append({"type": "slow", "slow_bp": rnd.choice((1, 1500, 2000, 3333, 10000, rnd.randint(1, 10000))),
                    "slow_ms": rnd.choice((50, 100, 2000, _ms(rnd, 50, 10_000), MAX_BATTLE_MS))})
    if rnd.random() < 0.25:
        out.append({"type": "reveal"})
    if rnd.random() < 0.25:
        out.append({"type": "mark"})
    return out


def _even_out(rnd: random.Random, enemies: list[dict], towers: list[dict], damage: dict) -> None:
    """Pulls the stats of a random config close enough for its towers and aliens to
    fight for a while: with values from their whole ranges, most battles are over in
    one hit or never see one, and the rules that need several hits go untested."""
    for e in enemies:
        e.update(hp_x100=rnd.randint(2000, 200_000), armor=rnd.choice((0, 30, 150, 1000)),
                 shield_x100=rnd.choice((0, 0, rnd.randint(100, 30_000))), speed_mtps=rnd.randint(200, 3000), leak_lives=1)
    for t in towers:
        t.update(cost_credits=rnd.randint(1, 200), damage_x100=rnd.choice((0, 1, rnd.randint(100, 5000))),
                 shots_per_s_x100=rnd.choice((0, rnd.randint(30, 1000), rnd.randint(30, 1000))),
                 range_mt=rnd.randint(1500, 7000), splash_mt=rnd.choice((0, 0, rnd.randint(1, 1500))))
    damage["counter_ratings_bp"].update(strong=rnd.randint(10_000, 20_000), neutral=10_000, weak=rnd.randint(1, 10_000))
    damage["min_damage_x100"] = rnd.choice((0, 1, 100))


def _hide_and_seek(rnd: random.Random, data: dict) -> None:
    """Turns an evenly matched config into one about cloaks: most aliens cloaked or
    titans, reveals that lapse within a few ticks, towers that hold a target long
    enough to lose sight of it, short-sighted beacons, odd unrevealed shares and
    marks, and a tower that hits only titans. Ordinary configs almost never put
    these together, and the rules between them then go untested."""
    for e in data["enemies"]["enemies"]:
        if e["movement"] == "ground" and rnd.random() < 0.7:
            e["class"] = rnd.choice(("cloaked", "cloaked", "titan"))
    data["status_effects"]["reveal"]["linger_ms"] = rnd.choice((0, 50, 150, 500))
    data["status_effects"]["mark"]["damage_taken_bp"] = rnd.choice((777, 1000, 3333, 99_999))
    data["towers"]["retarget_ms"] = rnd.choice((1000, 2000, 5000))
    towers, counters = data["towers"]["towers"], data["counters"]["counters"]
    while len(towers) < 4:
        tid = f"t{len(towers)}"
        towers.append({**towers[0], "id": tid} if towers else {
            "id": tid, "cost_credits": 50, "damage_x100": 1000, "shots_per_s_x100": 200, "range_mt": 3000, "splash_mt": 0,
            "damage_type": "standard", "armor_pierce_bp": 0, "abilities": [], "targeting": "first"})
    roles = ["beacon", "gun", "splash", "titan_only"] + [rnd.choice(("beacon", "gun", "splash")) for _ in towers[4:]]
    for t, role in zip(towers, roles):
        row = counters[t["id"]] = {c: {"rating": "neutral"} for c in CLASSES}
        row["cloaked"]["unrevealed_damage_bp"] = 0
        t.update(damage_x100=rnd.randint(100, 3000), shots_per_s_x100=rnd.choice((400, 1000, 2000)), range_mt=rnd.randint(3000, 8000),
                 splash_mt=0, abilities=[])
        if role == "beacon":
            t["range_mt"] = rnd.randint(800, 2500)
            t["abilities"] = [{"type": "reveal"}] + ([{"type": "mark"}] if rnd.random() < 0.7 else [])
            row["cloaked"]["unrevealed_damage_bp"] = rnd.choice((0, 3333))
        elif role == "splash":
            t.update(splash_mt=rnd.randint(500, 3000))
            row["cloaked"]["unrevealed_damage_bp"] = rnd.choice((0, 0, 3333, 7777))
        elif role == "titan_only":
            for c in CLASSES:
                row[c]["rating"] = "neutral" if c == "titan" else "cant_hit"


def _random_raids(rnd: random.Random, enemies: list[dict], towers: list[dict]) -> dict:
    """The raids part of a random config: odd units, but ones that last a few hits."""
    def bp(*usual: int) -> int:
        return rnd.choice((*usual, rnd.randint(1, 40_000)))

    units = []
    for i in range(rnd.randint(1, 6)):
        abilities = []
        if rnd.random() < 0.35:
            abilities.append({"type": "shield_aura", "radius_mt": rnd.choice((0, 1000, 2000, rnd.randint(0, 6000))),
                              "shield_x100": rnd.randint(1, 20_000)})
        if rnd.random() < 0.35:
            abilities.append({"type": "disable_tower", "reach_mt": rnd.randint(0, 4000), "duration_ms": _ms(rnd, 50, 8000)})
        units.append({
            "id": f"u{i}", "alien": rnd.choice(enemies)["id"], "supply": rnd.randint(1, 8),
            "max_per_army": rnd.choice((0, 0, 1, 5)), "pvp": {"hp_bp": bp(10_000), "shield_bp": bp(0, 10_000), "speed_bp": bp(10_000)},
            "damage_x100": rnd.choice((0, rnd.randint(1, 9000), rnd.randint(1, 9000))),
            "attacks_per_s_x100": rnd.choice((0, 100, 2000, rnd.randint(20, 400))), "range_mt": rnd.choice((0, 1500, rnd.randint(500, 5000))),
            "structure_bp": rnd.choice((0, 10_000, 30_000, 3333)), "siege": rnd.random() < 0.3, "abilities": abilities,
        })
    return {
        "units": units, "ratings_bp": {"strong": bp(15_000), "neutral": bp(10_000), "weak": bp(5000, 0)},
        "versus": {a: {b: rnd.choice(("strong", "neutral", "weak")) for b in CLASSES} for a in CLASSES},
        "supply": {"base": rnd.randint(10, 60), "per_nexus_level": rnd.randint(0, 4)}, "time_limit_ms": 180_000,
        "garrison_interval_ms": rnd.choice((50, 1000, _ms(rnd, 50, 5000))),
        "towers": {"hp_x100": {t["id"]: rnd.randint(1, 60_000) for t in towers}, "hp_growth_bp": rnd.choice((0, 14_500, 9000))},
        "walls": {"hp_x100": rnd.randint(1, 50_000), "hold_ms": rnd.choice((0, 50, 4000, _ms(rnd, 0, 10_000)))},
        "bases": [], "attack_plans": [],
    }


def _random_bundle(rnd: random.Random) -> dict:
    """A config the loaders would accept, with values anywhere in their ranges, or
    (more than half the time) evenly matched."""
    def stat(lo: int) -> int:
        return rnd.choice((lo, lo + 1, MAX_STAT, rnd.randint(lo, 10 ** rnd.randint(1, 9))))

    def bp(lo: int, hi: int) -> int:
        return rnd.choice((lo, hi, rnd.randint(lo, hi), rnd.randint(lo, min(hi, 20000))))

    enemies = []
    for i in range(rnd.randint(1, 6)):
        movement = "air" if rnd.random() < 0.3 else "ground"
        enemies.append({
            "id": f"e{i}",
            "class": "air" if movement == "air" else rnd.choice([c for c in CLASSES if c != "air"]),
            "hp_x100": rnd.choice((stat(1), rnd.randint(1000, 50_000))),
            # Armor past what the cap allows is common, so the cap is tested.
            "armor": rnd.choice((0, 50, 150, 300, 1000, 20_000, stat(0))),
            "shield_x100": stat(0) if rnd.random() < 0.6 else 0,
            "speed_mtps": rnd.choice(SPECIAL_SPEEDS) if rnd.random() < 0.5 else rnd.randint(1, 5000),
            "movement": movement,
            "leak_lives": stat(1),
            "kill_credits_x100": stat(0),
            "abilities": [],
        })
    for e in enemies:  # now and then, one releases a same-moving alien that releases nothing (one level, D-034)
        same = [o for o in enemies[:enemies.index(e)] if o["movement"] == e["movement"] and not o["abilities"]]
        if same and rnd.random() < 0.3:
            e["abilities"].append({"type": "spawn_on_death", "enemy": rnd.choice(same)["id"],
                                   "count": rnd.choice((1, 2, 6, CORE_MAX_RELEASE))})
    damage_types = ("standard", "emp", "thermal")
    towers, counters = [], {}
    for i in range(rnd.randint(0, 6)):
        tid = f"t{i}"
        towers.append({
            "id": tid,
            "cost_credits": stat(1),
            "damage_x100": stat(0),
            "shots_per_s_x100": rnd.choice((0, 1, 50, 200, 200, 800, 2000, 2001, rnd.randint(1, 5000))),
            "range_mt": rnd.choice((0, 1, 1000, 3000, rnd.randint(0, 20000), MAX_STAT)),
            "splash_mt": rnd.choice((0, 0, 1, 1000, rnd.randint(0, 5000))),
            "damage_type": rnd.choice(damage_types),
            "armor_pierce_bp": rnd.choice((0, 7500, 10000, rnd.randint(0, 10000))),
            "abilities": _random_abilities(rnd),
            "targeting": rnd.choice(tuple(TARGETING)),
        })
        counters[tid] = {c: {"rating": rnd.choice(("strong", "neutral", "weak", "cant_hit"))} for c in CLASSES}
        counters[tid]["cloaked"]["unrevealed_damage_bp"] = rnd.choice((0, 5000, 10000, bp(0, CORE_MAX_MULT_BP)))
    bundle = {
        "config_hash": "%064x" % rnd.getrandbits(256),
        "data": {
            "manifest": {"config_version": rnd.randint(1, MAX_STAT)},
            "enemies": {"enemies": enemies},
            "towers": {
                "towers": towers,
                "retarget_ms": rnd.choice((50, 250, 2000, 5000, _ms(rnd, 50, 5000))),
                "field_upgrades": {
                    "max_level": rnd.randint(1, CORE_MAX_LEVEL),
                    "first_upgrade_cost_bp": bp(0, CORE_MAX_SCALE_BP),
                    "cost_growth_bp": bp(0, CORE_MAX_SCALE_BP),
                    "damage_growth_bp": bp(0, CORE_MAX_SCALE_BP),
                    "range_step_bp": bp(0, CORE_MAX_SCALE_BP),
                    "sell_refund_bp": bp(0, 10000),
                },
            },
            "counters": {"counters": counters},
            "damage": {
                "counter_ratings_bp": {"strong": bp(0, CORE_MAX_MULT_BP), "neutral": bp(0, CORE_MAX_MULT_BP),
                                       "weak": bp(0, CORE_MAX_MULT_BP), "cant_hit": 0},
                "shield_multipliers_bp": {t: bp(1, CORE_MAX_MULT_BP) for t in damage_types},
                "armor_constant": rnd.choice((1, 100, stat(1))),
                "max_reduction_bp": rnd.choice((0, 6000, 6000, bp(0, 10000))),
                "min_damage_x100": rnd.choice((0, 1, 100, stat(0))),
            },
            "status_effects": {
                "slow": {"max_total_bp": rnd.choice((0, 4000, 4000, 9999, 10000, rnd.randint(0, 10000)))},
                "reveal": {"linger_ms": rnd.choice((0, 50, 500, 3000, _ms(rnd, 0, 60_000)))},
                "mark": {"damage_taken_bp": rnd.choice((0, 1, 1000, bp(0, CORE_MAX_MULT_BP))), "stacks": False},
                "shield_regen": {"per_second_x100": rnd.choice((0, 1, 1500, stat(0))),
                                 "delay_ms": rnd.choice((0, 50, 3000, _ms(rnd, 0, 60_000)))},
            },
        },
    }
    if rnd.random() < 0.6:
        _even_out(rnd, enemies, towers, bundle["data"]["damage"])
        if rnd.random() < 0.6:
            _hide_and_seek(rnd, bundle["data"])
    return bundle


def _raid_bundle(rnd: random.Random) -> dict:
    """A random config with raids, always evenly matched: a raid is about long fights."""
    while True:
        bundle = _random_bundle(rnd)
        if bundle["data"]["towers"]["towers"]:
            break
    data = bundle["data"]
    _even_out(rnd, data["enemies"]["enemies"], data["towers"]["towers"], data["damage"])
    data["raids"] = _random_raids(rnd, data["enemies"]["enemies"], data["towers"]["towers"])
    return bundle


def _combat_map(rnd: random.Random) -> tuple[list[dict], list[list[int]]]:
    """A compact map like a real stage: zigzag lanes from the top edge down a
    few tiles' width, straight air routes, and build tiles right beside them."""
    width, height = rnd.randint(5, 12), rnd.randint(8, 18)
    lanes, tiles = [], []
    for i in range(rnd.randint(1, 3)):
        x, y = rnd.randrange(width), 0
        points = [[x * 1000 + 500, 0]]
        while y < height - 1:
            y = min(height - 1, y + rnd.randint(1, 4))
            points.append([x * 1000 + 500, y * 1000 + 500])
            x = rnd.randrange(width)
            points.append([x * 1000 + 500, y * 1000 + 500])
        lane = {"id": f"l{i}", "ground": points}
        if rnd.random() < 0.6:
            lane["air"] = [points[0], [width * 500, height * 1000]]
        lanes.append(lane)
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            for _ in range(rnd.randint(0, 2)):
                f = rnd.random()
                cx, cy = int(x0 + (x1 - x0) * f) // 1000, int(y0 + (y1 - y0) * f) // 1000
                tile = [min(max(cx + rnd.choice((-1, 1, 0, 2, -2)), 0), CORE_MAX_TILE),
                        min(max(cy + rnd.choice((-1, 1, 0)), 0), CORE_MAX_TILE)]
                if tile not in tiles:
                    tiles.append(tile)
    return lanes, tiles[:24]


def random_spec(rnd: random.Random, bundle: dict, profile: str, battle_id: str) -> dict:
    """A JSON battle spec that sim/core/battle_spec.gd accepts, using bundle's enemies."""
    enemies = [e for e in bundle_enemies(bundle)
               if all(a["type"] in SUPPORTED_ENEMY_ABILITIES for a in e["abilities"])]
    if not enemies:
        raise ValueError("no enemy this sim version can spawn")
    edges = profile == "edges"
    long_run = profile == "long"
    combat = profile == "combat"
    span = rnd.choice((2_000, 20_000, 60_000)) if not long_run else rnd.choice((200_000, MAX_COORD_MT))
    lanes = []
    combat_tiles: list[list[int]] = []
    if combat:
        lanes, combat_tiles = _combat_map(rnd)
    for i in range(0 if combat else rnd.randint(1, 3 if not edges else 4)):
        if edges and rnd.random() < 0.35:
            ground = rnd.choice((
                [[0, 0], [1, 0]],  # one thousandth of a tile long
                [[5, 5], [5, 5], [5, 5], [9, 5]],
                [[0, 0], [MAX_COORD_MT, MAX_COORD_MT]],
                [[0, MAX_COORD_MT], [MAX_COORD_MT, 0], [0, 0]],
                [[100, 100], [900, 100], [100, 100], [900, 100]],  # doubles back
                [[0, 0], [0, 0], [3, 4]],
            ))
        else:
            ground = _walk(rnd, rnd.randint(2, 7), span)
        lane = {"id": f"l{i}", "ground": ground}
        if rnd.random() < 0.5:
            lane["air"] = _walk(rnd, rnd.randint(2, 3), span, tuple(ground[0]))
        lanes.append(lane)
    if all(e["movement"] == "air" for e in enemies) and not any("air" in lane for lane in lanes):
        lanes[0]["air"] = _walk(rnd, 2, span, tuple(lanes[0]["ground"][0]))  # somewhere for them to fly
    air_lanes = [lane["id"] for lane in lanes if "air" in lane]
    usable = [e for e in enemies if e["movement"] != "air" or air_lanes]
    ground_lanes = [lane["id"] for lane in lanes]

    # Half the combat battles are about status effects (D-041): more cloaked
    # aliens, and more of the towers that slow, reveal and mark.
    effects = combat and rnd.random() < 0.5
    cloaked = [e for e in usable if e["class"] == "cloaked"]

    # Total aliens, to keep a case quick for the model, which plays every tick.
    budget = 8 if long_run else (60 if combat else 40)
    waves = []
    for _ in range(rnd.randint(1, 3)):
        groups = []
        for _ in range(rnd.randint(1, 3)):
            if budget <= 0 and groups:
                break
            enemy = rnd.choice(cloaked if effects and cloaked and rnd.random() < 0.5 else usable)
            lane = rnd.choice(air_lanes if enemy["movement"] == "air" else ground_lanes)
            count = rnd.randint(1, max(1, min(budget, 25 if not edges else 60)))
            budget -= count
            if combat:
                interval = rnd.choice((0, 50, 250, 500, _ms(rnd, 0, 1500)))
                jitter = rnd.choice((0, 0, 200, _ms(rnd, 0, 1000)))
            elif edges:
                interval = rnd.choice((0, 0, 50, _ms(rnd, 0, 3000)))
                jitter = rnd.choice((0, 50, _ms(rnd, 0, 2000), _ms(rnd, 0, 2000), _ms(rnd, 0, MAX_BATTLE_MS)))
            if not combat and not edges:
                interval = _ms(rnd, 0, 2000)
                jitter = 0 if rnd.random() < 0.4 else _ms(rnd, 0, 1500)
            far = edges and rnd.random() < 0.2  # now and then, a group that may never arrive
            groups.append({
                "enemy": enemy["id"], "lane": lane, "count": count,
                "offset_ms": _ms(rnd, 0, MAX_BATTLE_MS if far else 5000),
                "interval_ms": interval, "jitter_ms": jitter,
            })
        late = edges and rnd.random() < 0.15
        waves.append({
            "start_ms": _ms(rnd, 0, MAX_BATTLE_MS if late else 40_000),
            "hp_bp": (rnd.choice((1, 10000, 1_000_000)) if edges else
                      rnd.choice((300, 2000, 10000, 10900, rnd.randint(1, 30000))) if combat else
                      rnd.choice((10000, 10900, rnd.randint(1, 30000)))),
            "credits_bp": rnd.choice((10000, 10300, rnd.randint(0, 20000))) if not edges else rnd.choice((0, 1_000_000)),
            "groups": groups,
        })
    if long_run:
        max_ms = _ms(rnd, 300_000, 1_000_000)
    elif edges:
        max_ms = rnd.choice((50, 100, 4950, 5000, 5050, _ms(rnd, 50, 90_000)))
    elif combat:
        max_ms = _ms(rnd, 30_000, 120_000)
    else:
        max_ms = _ms(rnd, 2_000, 90_000)

    # Field towers: build tiles near the lanes, and commands that place, upgrade
    # and sell on them, some of which the state will refuse.
    buildable = sorted(t["id"] for t in bundle_towers(bundle)
                       if all(a["type"] in SUPPORTED_TOWER_ABILITIES for a in t["abilities"]))
    if combat:
        tower_set = rnd.sample(buildable, max(0, len(buildable) - (rnd.random() < 0.3)))
    else:
        tower_set = rnd.sample(buildable, rnd.randint(0, len(buildable))) if buildable else []
    abilities = {t["id"]: t["abilities"] for t in bundle_towers(bundle)}
    to_place = tower_set + (3 * [t for t in tower_set if abilities[t]] if effects else [])
    rules = tuple(TARGETING)
    tiles: list[list[int]] = combat_tiles
    for _ in range(0 if combat else rnd.randint(0, 10)):
        lane = rnd.choice(lanes)
        px, py = rnd.choice(lane["ground"])
        tile = [min(max(px // 1000 + rnd.randint(-3, 3), 0), CORE_MAX_TILE),
                min(max(py // 1000 + rnd.randint(-3, 3), 0), CORE_MAX_TILE)]
        if tile not in tiles:
            tiles.append(tile)
    last_tick = max_ms // MS_PER_TICK - 1
    commands = []
    if tiles and combat:
        # Build early, then upgrade, sell and rebuild while the waves come.
        ticks_ = sorted([rnd.randint(0, min(last_tick, 60)) for _ in range(rnd.randint(2, 10))] +
                        [rnd.randint(0, min(last_tick, 2000)) for _ in range(rnd.randint(0, 18))])
        for tick in ticks_:
            roll = rnd.random()
            tile = rnd.choice(tiles)
            if (roll < 0.5 or tick <= 60) and tower_set:
                commands.append({"tick": tick, "type": "place", "args": {"tower": rnd.choice(to_place), "tile": tile}})
            elif roll < 0.65:
                commands.append({"tick": tick, "type": "retarget", "args": {"tile": tile, "rule": rnd.choice(rules)}})
            elif roll < 0.9:
                commands.append({"tick": tick, "type": "upgrade", "args": {"tile": tile}})
            else:
                commands.append({"tick": tick, "type": "sell", "args": {"tile": tile}})
    elif tiles:
        for tick in sorted(rnd.randint(0, min(last_tick, rnd.choice((40, 400, 1200)))) for _ in range(rnd.randint(0, 14))):
            roll = rnd.random()
            tile = rnd.choice(tiles)
            if roll < 0.6 and tower_set:
                commands.append({"tick": tick, "type": "place", "args": {"tower": rnd.choice(tower_set), "tile": tile}})
            elif roll < 0.7:
                commands.append({"tick": tick, "type": "retarget", "args": {"tile": tile, "rule": rnd.choice(rules)}})
            elif roll < 0.85:
                commands.append({"tick": tick, "type": "upgrade", "args": {"tile": tile}})
            else:
                commands.append({"tick": tick, "type": "sell", "args": {"tile": tile}})
    # Now and then the player calls a wave early (D-036), sometimes when none is left.
    for _ in range(rnd.choice((0, 0, 1, 2, 4))):
        commands.append({"tick": rnd.randint(0, min(last_tick, rnd.choice((100, 1200, 4000)))), "type": "call_wave", "args": {}})
    rift = _random_rift(rnd, lanes, tower_set, commands, last_tick) if rnd.random() < 0.4 else {}
    commands.sort(key=lambda c: c["tick"])  # stable: same-tick commands keep their order
    return rift | {
        "battle_id": battle_id, "mode": "pve", "seed": _seed(rnd), "max_ms": max_ms,
        "call_credits_per_s": rnd.choice((0, 1, 1, 3)) if not edges else rnd.choice((0, MAX_STAT)),
        "call_credits_max": rnd.choice((0, 15, 15, 100)) if not edges else rnd.choice((0, 1, MAX_STAT)),
        "clean_wave_credits": rnd.choice((0, 10, 25)) if not edges else rnd.choice((0, MAX_STAT)),
        "lives": rnd.choice((1, 3, 20, 20, 50, MAX_STAT)) if edges else rnd.choice((5, 20, 20, 100, 1000)),
        "credits": (rnd.choice((0, 1, MAX_STAT)) if edges else
                    rnd.choice((300, 2000, 5000, 100_000)) if combat else rnd.choice((0, 300, 500, 2000, 2000, 100_000))),
        "towers": tower_set,
        "map": {"lanes": lanes, "build_tiles": tiles}, "waves": waves, "commands": commands,
    }


def _random_rift(rnd: random.Random, lanes: list[dict], tower_set: list[str], commands: list[dict], last_tick: int) -> dict:
    """A Rift level's part of a spec, and the commander's uses of the ability, added to commands:
    aimed near the lanes, some before it's ready again."""
    rift: dict = {
        "difficulty_bp": rnd.choice((1, 10000, 10200, 14000, rnd.randint(1, 60_000), CORE_MAX_SCALE_BP)),
        "all_towers_bp": rnd.choice((0, 300, 4500, 9999)),
        "tower_bonus_bp": {t: rnd.choice((53, 800, 10_000)) for t in tower_set if rnd.random() < 0.3},
    }
    if rnd.random() < 0.8:
        kind = rnd.choice(tuple(ABILITIES))
        rift["ability"] = {
            "type": kind, "cooldown_ms": rnd.choice((50, 5000, _ms(rnd, 50, 60_000))),
            "radius_mt": rnd.choice((0, 2000, 6000, rnd.randint(500, 30_000), MAX_STAT)) if kind != "rally" else 0,
            "damage_x100": rnd.choice((0, 5000, rnd.randint(1, 200_000), MAX_STAT)) if kind == "orbital_strike" else 0,
            "duration_ms": rnd.choice((50, 3000, _ms(rnd, 0, 20_000))) if kind != "orbital_strike" else 0,
            "rate_bp": rnd.choice((0, 5000, 9999, 100_000)) if kind == "rally" else 0,
        }
        for _ in range(rnd.randint(1, 6)):
            x, y = rnd.choice(rnd.choice(lanes)["ground"])
            tile = [min(max(v // 1000 + rnd.randint(-2, 2), 0), CORE_MAX_TILE) for v in (x, y)]
            commands.append({"tick": rnd.randint(0, min(last_tick, rnd.choice((200, 1200, 4000)))), "type": "ability",
                             "args": {"tile": tile} if kind != "rally" else {}})
    return {"rift": rift}


def random_raid_spec(rnd: random.Random, bundle: dict, battle_id: str) -> dict:
    """A JSON raid spec that the loaders accept: a small base beside its lanes and an
    army that deploys in bursts, now and then more units than it has."""
    lanes, tiles = _combat_map(rnd)
    last = lanes[0]["ground"][-1]
    for lane in lanes:
        lane["ground"][-1] = list(last)  # every lane ends at the Core
        if len(lane["ground"]) > 2:
            lane["ground"][-2] = [lane["ground"][-2][0], last[1]]
        if all(p == lane["ground"][0] for p in lane["ground"]):
            lane["ground"][0] = [last[0], 0]
        lane["air"] = [list(lane["ground"][0]), list(last)] if lane["ground"][0] != last else [[last[0], 0], list(last)]
    data, part = bundle["data"], bundle["data"]["raids"]
    towers, units = bundle_towers(bundle), bundle_units(bundle)
    level = rnd.randint(0, 10)
    room = part["supply"]["base"] + part["supply"]["per_nexus_level"] * level
    army: dict[str, int] = {}
    for _ in range(rnd.randint(1, 25)):
        u = rnd.choice(units)
        if u["supply"] <= room and (u["max_per_army"] == 0 or army.get(u["id"], 0) < u["max_per_army"]):
            army[u["id"]] = army.get(u["id"], 0) + 1
            room -= u["supply"]
    if not army:
        u = min(units, key=lambda u: (u["supply"], u["id"]))
        army[u["id"]] = 1  # the least supply any random config gives is 10, and the most a unit takes there 8
    max_ms = rnd.choice((part["time_limit_ms"], _ms(rnd, 20_000, 120_000)))
    last_tick = max_ms // MS_PER_TICK - 1
    walls = {}
    for _ in range(rnd.randint(0, 6)):
        lane = rnd.choice(lanes)
        length = build_length(lane["ground"])
        if length > 2:
            walls[(lane["id"], rnd.randint(1, length - 1))] = True
    deploys = [u for u, n in army.items() for _ in range(n)]
    rnd.shuffle(deploys)
    deploys = deploys[:len(deploys) if rnd.random() < 0.8 else rnd.randint(1, len(deploys))]
    deploys += [rnd.choice(sorted(army)) for _ in range(rnd.choice((0, 0, 0, 2)))]
    commands, tick = [], rnd.randint(0, 100)
    favorite = rnd.choice(lanes)["id"]
    for u in deploys:
        tick = min(last_tick, tick + rnd.choice((0, 0, 5, 20, rnd.randint(0, 200))))
        commands.append({"tick": tick, "type": "deploy", "args": {"unit": u, "lane": rnd.choice((favorite, rnd.choice(lanes)["id"]))}})
    return {
        "battle_id": battle_id, "mode": "raid", "seed": _seed(rnd), "max_ms": max_ms,
        "base": {
            "core": [min(last[0] // 1000, CORE_MAX_TILE), min(last[1] // 1000, CORE_MAX_TILE)],
            "core_hp_x100": rnd.choice((rnd.randint(1, 5000), rnd.randint(5000, 300_000))),
            "lanes": lanes,
            "towers": [{"tower": rnd.choice(towers)["id"], "tile": t, "level": rnd.randint(1, min(4, data["towers"]["field_upgrades"]["max_level"])),
                        "targeting": rnd.choice(tuple(TARGETING))} for t in tiles[:rnd.choice((0, 3, 8, 12))]],
            "walls": [{"lane": lane, "at_mt": at} for lane, at in walls],
            "garrison": [{"unit": rnd.choice(units)["id"], "count": rnd.randint(1, 4)} for _ in range(rnd.choice((0, 1, 3, 5)))],
        },
        "army": {"nexus_level": level, "units": [{"unit": u, "count": n} for u, n in army.items()]},
        "commands": commands,
    }


def build_length(points: list) -> int:
    return sum(math.isqrt((x1 - x0) ** 2 + (y1 - y0) ** 2) for (x0, y0), (x1, y1) in zip(points, points[1:]))


def _raid_breaks(case: Case) -> list[Case]:
    """The raid with each of its own inputs pushed past the core's limits, one at a time."""
    raid = case.raid
    unit = next(i for i, n in enumerate(raid.army) if n)
    spot = BaseTower(0, 0, 0, 1, 0)
    out = []

    def add(what: str, raid_changes: dict | None = None, **changes) -> None:
        if raid_changes is not None:
            changes["raid"] = dataclasses.replace(raid, **raid_changes)
        out.append(dataclasses.replace(case, **changes, valid=False, broken=f"raid: {what}"))

    for stat, bad in (("hp_x100", 0), ("armor", -1), ("shield_x100", MAX_STAT + 1), ("speed_mtps", 0), ("class_index", len(CLASSES)),
                      ("supply", 0), ("max_count", -1), ("damage_x100", -1), ("attacks_per_s_x100", -1), ("range_mt", -1),
                      ("structure_bp", CORE_MAX_MULT_BP + 1), ("aura_radius_mt", -1), ("aura_shield_x100", MAX_STAT + 1),
                      ("disable_reach_mt", -1), ("disable_ticks", CORE_MAX_TICKS + 1)):
        add(f"unit {stat}", {"units": raid.units[:-1] + (dataclasses.replace(raid.units[-1], **{stat: bad}),)})
    hp = raid.rules.tower_hp_x100
    for stat, bad in (("tower_hp_growth_bp", -1), ("wall_hp_x100", 0), ("wall_hold_ticks", -1), ("garrison_interval_ticks", 0),
                      ("tower_hp_x100", hp + (1,)), ("tower_hp_x100", (0,) + hp[1:]),
                      ("versus_bp", ((CORE_MAX_MULT_BP + 1,) * 6,) * 6)):
        add(f"{stat} {bad if isinstance(bad, int) else len(bad)}", {"rules": dataclasses.replace(raid.rules, **{stat: bad})})
    for stat, bad in (("core_col", -1), ("core_row", CORE_MAX_TILE + 1), ("core_hp_x100", 0)):
        add(stat, {stat: bad})
    for what, tower in (("unknown tower", {"tower_index": len(case.towers)}), ("tower level 0", {"level": 0}),
                        ("tower past the top level", {"level": case.upgrades.max_level + 1}),
                        ("tower rule", {"targeting": len(TARGETING)}), ("tower off the map", {"col": CORE_MAX_TILE + 1})):
        add(what, {"towers": raid.towers + (dataclasses.replace(spot, **tower),)})
    add("two towers on a tile", {"towers": (spot, spot)})
    for what, wall in (("wall at the entrance", (0, 0)), ("wall at the end", (0, build_length(case.lanes[0].ground))),
                       ("wall on no lane", (len(case.lanes), 1))):
        add(what, {"walls": raid.walls + (wall,)})
    add("two walls in one place", {"walls": ((0, 1), (0, 1))})
    add("unknown garrison unit", {"garrison": raid.garrison + (len(raid.units),)})
    add("garrison too big", {"garrison": (0,) * (CORE_MAX_UNITS + 1)})
    add("army list too long", {"army": raid.army + (0,)})
    add("empty army", {"army": (0,) * len(raid.army)})
    add("over its supply", {"supply_limit": sum(n * u.supply for n, u in zip(raid.army, raid.units)) - 1})
    add("too many of a unit", {
        "units": tuple(dataclasses.replace(u, max_count=1) if i == unit else u for i, u in enumerate(raid.units)),
        "army": tuple(2 if i == unit else 0 for i in range(len(raid.army))), "supply_limit": MAX_STAT})
    add("lane without air", lanes=case.lanes + (Lane(case.lanes[0].ground),))
    add("build tiles", build_tiles=((0, 0),))
    add("a wave", wave_starts=(0,))
    add("a tower set", tower_set=(0,))
    deploy = KINDS["deploy"]
    for what, bad in (("unknown unit", Command(0, deploy, -1, 0, 0, -1, len(raid.units), 0)),
                      ("unknown lane", Command(0, deploy, -1, 0, 0, -1, unit, len(case.lanes))),
                      ("deploy names a tower", Command(0, deploy, 0, 0, 0, -1, unit, 0)),
                      ("a PvE command", Command(0, KINDS["call_wave"], -1, 0, 0, -1, unit, 0))):
        add(what, commands=(bad,) + case.commands)
    return out


def _break_raid(rnd: random.Random, case: Case) -> Case:
    return rnd.choice(_raid_breaks(case))


def misuse_cases(seed: int, frozen_bundle: dict) -> list[Case]:
    """Every way to break a raid and every command misuse, once each: the random
    invalid cases alone would skip some in a short run."""
    rnd = random.Random(f"aetd-sim-misuse:{seed}")
    raid = case_from_spec(frozen_bundle, random_raid_spec(rnd, frozen_bundle, "misuse-raid"), "misuse-raid")
    while True:
        stage = case_from_spec(frozen_bundle, random_spec(rnd, frozen_bundle, "combat", "misuse"), "misuse")
        if stage.build_tiles:
            break
    stage = dataclasses.replace(stage, commands=(), rift=None)
    rift = Rift(tuple(10000 for _ in stage.towers))
    levels = {name: dataclasses.replace(stage, rift=dataclasses.replace(rift, ability=Ability(kind)))
              for name, kind in {"a Rift level without an ability": 0, **ABILITIES}.items()}
    out = _raid_breaks(raid) + _rift_breaks(stage)
    out.append(dataclasses.replace(raid, rift=rift, valid=False, broken="rift: in a raid"))
    out += [dataclasses.replace(stage, commands=(bad,), valid=False, broken=f"command: {what}") for what, bad in _bad_commands(stage)]
    return out + [dataclasses.replace(level, commands=(bad,), valid=False, broken=f"command: {what} ({name})")
                  for name, level in levels.items() for what, bad in _bad_commands(level) if what.startswith("ability")]


def _break_one(rnd: random.Random, case: Case) -> Case:
    """Pushes exactly one value past the core's limits."""
    lanes = list(case.lanes)
    groups = list(case.groups)
    enemies = list(case.enemies)
    choice = rnd.randrange(13 + len(_BREAK_M1))
    if choice >= 13:
        return _BREAK_M1[choice - 13](rnd, case)
    if choice == 0:
        return dataclasses.replace(case, seed=rnd.choice((-1, MAX_SEED + 1)), broken="seed")
    if choice == 1:
        return dataclasses.replace(case, max_ticks=rnd.choice((0, -5, CORE_MAX_TICKS + 1)), broken="max_ticks")
    if choice == 2:
        i = rnd.randrange(len(enemies))
        stat, bad = rnd.choice((("hp_x100", 0), ("hp_x100", MAX_STAT + 1), ("armor", -1), ("shield_x100", -1),
                                ("speed_mtps", 0), ("speed_mtps", MAX_STAT + 1), ("leak_lives", 0)))
        enemies[i] = dataclasses.replace(enemies[i], **{stat: bad})
        return dataclasses.replace(case, enemies=tuple(enemies), broken=f"enemy {i} {stat}")
    if choice == 3:
        i = rnd.randrange(len(lanes))
        points = list(lanes[i].ground)
        j = rnd.randrange(len(points))
        points[j] = (rnd.choice((-1, MAX_COORD_MT + 1)), points[j][1])
        lanes[i] = dataclasses.replace(lanes[i], ground=tuple(points))
        return dataclasses.replace(case, lanes=tuple(lanes), broken=f"lane {i} coordinate")
    if choice == 4:
        i = rnd.randrange(len(lanes))
        lanes[i] = dataclasses.replace(lanes[i], ground=(lanes[i].ground[0],) * rnd.randint(1, 3))
        return dataclasses.replace(case, lanes=tuple(lanes), broken=f"lane {i} has one point")
    g = rnd.randrange(len(groups))
    if choice == 5:
        groups[g] = dataclasses.replace(groups[g], enemy_index=rnd.choice((-1, len(enemies))))
    elif choice == 6:
        groups[g] = dataclasses.replace(groups[g], lane_index=rnd.choice((-1, len(lanes))))
    elif choice == 7:
        groups[g] = dataclasses.replace(groups[g], count=rnd.choice((0, SEQ_MASK + 1)))
    elif choice == 8:
        groups[g] = dataclasses.replace(groups[g], first_tick=rnd.choice((-1, CORE_MAX_FIRST_TICK + 1)))
    elif choice == 9:
        groups[g] = dataclasses.replace(groups[g], interval_ticks=rnd.choice((-1, CORE_MAX_TICKS + 1)))
    elif choice == 10:
        groups[g] = dataclasses.replace(groups[g], jitter_ticks=rnd.choice((-1, CORE_MAX_TICKS + 1)))
    elif choice == 11:
        # An air alien on a lane with no air route.
        enemies.append(Enemy(100, 0, 0, 100, True, 1))
        lanes[groups[g].lane_index] = dataclasses.replace(lanes[groups[g].lane_index], air=())
        groups[g] = dataclasses.replace(groups[g], enemy_index=len(enemies) - 1)
        return dataclasses.replace(case, enemies=tuple(enemies), lanes=tuple(lanes), groups=tuple(groups),
                                   broken=f"group {g} air alien without an air route")
    else:
        # Every group within its own limit, but more spawns in total than the plan can number.
        half = SEQ_MASK // 2 + 1
        groups = [dataclasses.replace(groups[0], count=half), dataclasses.replace(groups[0], count=half)]
        return dataclasses.replace(case, groups=tuple(groups), broken="too many spawns in total")
    return dataclasses.replace(case, groups=tuple(groups), broken=f"group {g} field {choice}")


def _break_tower(rnd: random.Random, case: Case) -> Case:
    towers = list(case.towers) or [Tower(100, 1000, 200, 3000, 0, 10000, 0, (10000,) * 6, 0)]
    i = rnd.randrange(len(towers))
    stat, bad = rnd.choice((("cost_credits", 0), ("cost_credits", MAX_STAT + 1), ("damage_x100", -1),
                            ("shots_per_s_x100", -1), ("range_mt", MAX_STAT + 1), ("splash_mt", -1),
                            ("shield_mult_bp", 0), ("shield_mult_bp", CORE_MAX_MULT_BP + 1), ("pierce_bp", 10001),
                            ("unrevealed_bp", CORE_MAX_MULT_BP + 1), ("rating_bp", -1), ("slow", (-1, 40)),
                            ("slow", (10001, 40)), ("slow", (2000, 0)), ("slow", (2000, CORE_MAX_TICKS + 1)),
                            ("slow", (0, 40))))
    if stat == "rating_bp":
        ratings = list(towers[i].rating_bp)
        ratings[rnd.randrange(len(ratings))] = rnd.choice((-1, CORE_MAX_MULT_BP + 1))
        towers[i] = dataclasses.replace(towers[i], rating_bp=tuple(ratings))
    elif stat == "slow":
        towers[i] = dataclasses.replace(towers[i], slow_bp=bad[0], slow_ticks=bad[1])
    else:
        towers[i] = dataclasses.replace(towers[i], **{stat: bad})
    return dataclasses.replace(case, towers=tuple(towers), broken=f"tower {i} {stat}")


def _break_rules(rnd: random.Random, case: Case) -> Case:
    roll = rnd.randrange(4)
    if roll == 0:
        stat, bad = rnd.choice((("max_level", 0), ("max_level", CORE_MAX_LEVEL + 1), ("sell_refund_bp", 10001),
                                ("cost_growth_bp", CORE_MAX_SCALE_BP + 1), ("damage_growth_bp", -1)))
        return dataclasses.replace(case, upgrades=dataclasses.replace(case.upgrades, **{stat: bad}), broken=f"upgrades {stat}")
    stat, bad = rnd.choice((("armor_constant", 0), ("max_reduction_bp", 10001), ("min_damage_x100", -1),
                            ("regen_per_second_x100", -1), ("regen_delay_ticks", CORE_MAX_TICKS + 1),
                            ("retarget_ticks", 0), ("slow_max_bp", -1), ("slow_max_bp", 10001),
                            ("reveal_ticks", -1), ("reveal_ticks", CORE_MAX_TICKS + 1),
                            ("mark_bp", -1), ("mark_bp", CORE_MAX_MULT_BP + 1)))
    return dataclasses.replace(case, rules=dataclasses.replace(case.rules, **{stat: bad}), broken=f"rules {stat}")


def _break_spec(rnd: random.Random, case: Case) -> Case:
    roll = rnd.randrange(6)
    if roll == 0:
        return dataclasses.replace(case, lives=rnd.choice((0, -1, MAX_STAT + 1)), broken="lives")
    if roll == 1:
        return dataclasses.replace(case, credits=rnd.choice((-1, MAX_STAT + 1)), broken="credits")
    if roll == 2:
        bad = rnd.choice((-1, len(case.towers)))
        return dataclasses.replace(case, tower_set=case.tower_set + (bad,), broken="tower set: unknown tower")
    if roll == 3 and case.tower_set:
        return dataclasses.replace(case, tower_set=case.tower_set + (case.tower_set[0],), broken="tower set: twice")
    if roll == 4 and case.build_tiles:
        return dataclasses.replace(case, build_tiles=case.build_tiles + (case.build_tiles[0],), broken="tile twice")
    tile = rnd.choice(((-1, 0), (0, CORE_MAX_TILE + 1)))
    return dataclasses.replace(case, build_tiles=case.build_tiles + (tile,), broken="tile out of range")


def _break_group_scale(rnd: random.Random, case: Case) -> Case:
    groups = list(case.groups)
    g = rnd.randrange(len(groups))
    stat, bad = rnd.choice((("hp_bp", 0), ("hp_bp", CORE_MAX_SCALE_BP + 1), ("credits_bp", -1)))
    groups[g] = dataclasses.replace(groups[g], **{stat: bad})
    return dataclasses.replace(case, groups=tuple(groups), broken=f"group {g} {stat}")


def _break_waves(rnd: random.Random, case: Case) -> Case:
    """Sim version 3's inputs: waves, calls, bonuses and targeting (D-036)."""
    roll = rnd.randrange(6)
    groups = list(case.groups)
    g = rnd.randrange(len(groups))
    if roll == 0:
        groups[g] = dataclasses.replace(groups[g], wave_index=rnd.choice((-1, len(case.wave_starts))))
        return dataclasses.replace(case, groups=tuple(groups), broken=f"group {g} unknown wave")
    if roll == 1 and case.wave_starts[groups[g].wave_index] > 0:
        groups[g] = dataclasses.replace(groups[g], first_tick=case.wave_starts[groups[g].wave_index] - 1)
        return dataclasses.replace(case, groups=tuple(groups), broken=f"group {g} before its wave")
    if roll == 2:
        return dataclasses.replace(case, wave_starts=case.wave_starts + (0,), broken="a wave with no group")
    if roll == 3:
        bad = Command(0, 4, -1, 1, 0)
        return dataclasses.replace(case, commands=(bad,) + case.commands, broken="call_wave with a tile")
    if roll == 4 and case.towers:
        towers = list(case.towers)
        i = rnd.randrange(len(towers))
        towers[i] = dataclasses.replace(towers[i], targeting=rnd.choice((-1, len(TARGETING))))
        return dataclasses.replace(case, towers=tuple(towers), broken=f"tower {i} targeting")
    field = rnd.choice(("call_credits_per_s", "call_credits_max", "clean_wave_credits"))
    return dataclasses.replace(case, **{field: rnd.choice((-1, MAX_STAT + 1))}, broken=field)


def _bad_commands(case: Case) -> list[tuple[str, Command]]:
    """Commands no loader would pass."""
    tiles = case.build_tiles or ((0, 0),)
    col, row = tiles[0]
    return [
        ("tick at the end", Command(case.max_ticks, 2, -1, col, row)),
        ("negative tick", Command(-1, 2, -1, col, row)),
        ("kind 0", Command(0, 0, -1, col, row)),
        ("unknown kind", Command(0, max(KINDS.values()) + 1, -1, col, row)),
        ("call_wave names a tile", Command(0, KINDS["call_wave"], -1, col + 1, row)),
        ("call_wave names a tower", Command(0, KINDS["call_wave"], 0, 0, 0)),
        ("not a build tile", Command(0, 2, -1, CORE_MAX_TILE, CORE_MAX_TILE)
         if (CORE_MAX_TILE, CORE_MAX_TILE) not in tiles else Command(0, 2, -1, -1, 0)),
        ("tower not in the set", Command(0, 1, len(case.towers), col, row)),
        ("upgrade names a tower", Command(0, 2, 0, col, row)),
        ("retarget names no rule", Command(0, KINDS["retarget"], -1, col, row)),
        ("retarget to an unknown rule", Command(0, KINDS["retarget"], -1, col, row, len(TARGETING))),
        ("retarget names a tower", Command(0, KINDS["retarget"], 0, col, row, 0)),
        ("retarget off the build tiles", Command(0, KINDS["retarget"], -1, -1, 0, 0)),
        ("upgrade names a rule", Command(0, 2, -1, col, row, 0)),
        ("deploy outside a raid", Command(0, KINDS["deploy"], -1, 0, 0, -1, 0, 0)),
        ("call_wave names a rule", Command(0, KINDS["call_wave"], -1, 0, 0, 0)),
        *([("ability in a battle without one", Command(0, KINDS["ability"], -1, 0, 0))] if not case.rift or not case.rift.ability.kind else [
            ("ability names a tower", Command(0, KINDS["ability"], 0, 0, 0)),
            ("ability names a rule", Command(0, KINDS["ability"], -1, 0, 0, 0)),
            ("ability off the map", Command(0, KINDS["ability"], -1, -1, 0)),
        ]),
    ]


def _rift_breaks(case: Case) -> list[Case]:
    """The case as a Rift level, with each of the level's inputs pushed past the core's limits."""
    good = Rift(tuple(10000 for _ in case.towers))
    out = [(f"ability {stat}", dataclasses.replace(good, ability=dataclasses.replace(good.ability, **{stat: bad}))) for stat, bad in (
        ("kind", len(ABILITIES) + 1), ("cooldown_ticks", 0), ("radius_mt", -1), ("damage_x100", MAX_STAT + 1),
        ("duration_ticks", CORE_MAX_TICKS + 1), ("rate_bp", CORE_MAX_MULT_BP + 1))]
    out += [("difficulty 0", dataclasses.replace(good, difficulty_bp=0)),
            ("a tower share too many", dataclasses.replace(good, tower_bp=good.tower_bp + (10000,))),
            ("a tower share below 0", dataclasses.replace(good, tower_bp=(-1,) + good.tower_bp[1:]))]
    return [dataclasses.replace(case, rift=rift, valid=False, broken=f"rift: {what}") for what, rift in out]


def _break_command(rnd: random.Random, case: Case) -> Case:
    """A command no loader would pass: the core must refuse the whole battle."""
    what, bad = rnd.choice(_bad_commands(case))
    build_tiles = case.build_tiles or ((0, 0),)
    commands = list(case.commands)
    if what in ("negative tick",) or not commands:
        commands.insert(0, bad)
    elif what == "tick at the end":
        commands.append(bad)
    else:
        commands.append(dataclasses.replace(bad, tick=commands[-1].tick))
    # Out of order: a tick before the one ahead of it.
    if rnd.random() < 0.2 and len(case.commands) >= 1 and case.commands[-1].tick > 0:
        what = "ticks out of order"
        last = case.commands[-1]
        commands = list(case.commands) + [dataclasses.replace(last, tick=last.tick - 1)]
    return dataclasses.replace(case, build_tiles=build_tiles, commands=tuple(commands), broken=f"command: {what}")


def _break_unsupported(rnd: random.Random, case: Case) -> Case:
    """A tower or alien with an ability this sim version doesn't run, in use."""
    if case.towers and rnd.random() < 0.5:
        i = rnd.randrange(len(case.towers))
        towers = list(case.towers)
        towers[i] = dataclasses.replace(towers[i], supported=False)
        tower_set = case.tower_set if i in case.tower_set else case.tower_set + (i,)
        return dataclasses.replace(case, towers=tuple(towers), tower_set=tower_set, broken=f"tower {i} unsupported")
    g = rnd.randrange(len(case.groups))
    enemies = list(case.enemies)
    e = case.groups[g].enemy_index
    enemies[e] = dataclasses.replace(enemies[e], supported=False)
    return dataclasses.replace(case, enemies=tuple(enemies), broken=f"enemy {e} unsupported")


def _break_release(rnd: random.Random, case: Case) -> Case:
    enemies = list(case.enemies)
    e = rnd.randrange(len(enemies))
    if len(enemies) >= 2 and rnd.random() < 0.3:
        # A chain: e releases f, which releases e. Same movement, so only the chain is wrong.
        f = (e + 1) % len(enemies)
        enemies[f] = dataclasses.replace(enemies[f], air=enemies[e].air, release_index=e, release_count=1)
        enemies[e] = dataclasses.replace(enemies[e], release_index=f, release_count=1)
        return dataclasses.replace(case, enemies=tuple(enemies), broken=f"enemies {e} and {f} release each other")
    bad = rnd.choice(((len(enemies), 1), (-2, 1), (e, 0), (e, CORE_MAX_RELEASE + 1)))
    enemies[e] = dataclasses.replace(enemies[e], release_index=bad[0], release_count=bad[1])
    return dataclasses.replace(case, enemies=tuple(enemies), broken=f"enemy {e} release")


_BREAK_M1 = (_break_tower, _break_rules, _break_spec, _break_group_scale, _break_command, _break_command,
             _break_command, _break_unsupported, _break_release, _break_waves, _break_waves)


def random_case(seed: int, index: int, frozen_bundle: dict) -> Case:
    rnd = random.Random(f"aetd-sim-fuzz:{seed}:{index}")
    profile = PROFILE_CYCLE[index % len(PROFILE_CYCLE)]
    battle_id = f"fuzz-{seed}-{index}"
    if profile in ("raid", "raid_config") or (profile == "invalid" and rnd.random() < 0.4):
        bundle = _raid_bundle(rnd) if profile == "raid_config" else frozen_bundle
        case = dataclasses.replace(case_from_spec(bundle, random_raid_spec(rnd, bundle, battle_id), battle_id), profile=profile)
        return dataclasses.replace(_break_raid(rnd, case), valid=False) if profile == "invalid" else case
    bundle = _random_bundle(rnd) if profile == "random_config" else frozen_bundle
    spec_profile = rnd.choice(("typical", "combat", "combat")) if profile in ("random_config", "invalid") else profile
    case = case_from_spec(bundle, random_spec(rnd, bundle, spec_profile, battle_id), battle_id)
    case = dataclasses.replace(case, profile=profile)
    if profile == "invalid":
        case = dataclasses.replace(_break_one(rnd, case), valid=False)
    return case


# ---------------------------------------------------------------------------
# Shrinking


def _smaller(case: Case):
    """Candidate cases one step simpler than case, biggest cuts first. A shorter
    battle comes first: it makes every later candidate quicker to run."""
    for max_ticks in (1, case.max_ticks // 4, case.max_ticks // 2, case.max_ticks * 3 // 4):
        if 1 <= max_ticks < case.max_ticks:
            yield dataclasses.replace(case, max_ticks=max_ticks)
    groups = list(case.groups)
    for i in range(len(groups)):
        if len(groups) > 1:
            yield dataclasses.replace(case, groups=tuple(groups[:i] + groups[i + 1:]))
    for i, g in enumerate(groups):
        for change in (
            {"count": 1}, {"count": max(1, g.count // 4)}, {"count": max(1, g.count // 2)},
            {"jitter_ticks": 0}, {"interval_ticks": 0},
            {"first_tick": 0}, {"first_tick": g.first_tick // 2},
        ):
            smaller = dataclasses.replace(g, **change)
            if smaller != g:
                yield dataclasses.replace(case, groups=tuple(groups[:i] + [smaller] + groups[i + 1:]))
    lanes = list(case.lanes)
    for i, lane in enumerate(lanes):
        if lane.air and not any(g.lane_index == i and case.enemies[g.enemy_index].air for g in groups
                                if 0 <= g.enemy_index < len(case.enemies)):
            yield dataclasses.replace(case, lanes=tuple(lanes[:i] + [dataclasses.replace(lane, air=())] + lanes[i + 1:]))
        for j in range(1, len(lane.ground) - 1):
            ground = lane.ground[:j] + lane.ground[j + 1:]
            yield dataclasses.replace(case, lanes=tuple(lanes[:i] + [dataclasses.replace(lane, ground=ground)] + lanes[i + 1:]))
    commands = list(case.commands)
    for i in range(len(commands)):
        yield dataclasses.replace(case, commands=tuple(commands[:i] + commands[i + 1:]))
    used = {(c.col, c.row) for c in commands}
    tiles = [t for t in case.build_tiles if t in used]
    if len(tiles) < len(case.build_tiles):
        yield dataclasses.replace(case, build_tiles=tuple(tiles))
    placed = {c.tower_index for c in commands if c.kind == 1}
    tower_set = tuple(t for t in case.tower_set if t in placed)
    if len(tower_set) < len(case.tower_set):
        yield dataclasses.replace(case, tower_set=tower_set)
    if case.seed != 0:
        yield dataclasses.replace(case, seed=0)
    if case.rift and not any(c.kind == KINDS["ability"] for c in commands):
        yield dataclasses.replace(case, rift=None)
    if case.raid:
        raid = case.raid
        for name in ("towers", "walls", "garrison"):
            items = getattr(raid, name)
            for i in range(len(items)):
                yield dataclasses.replace(case, raid=dataclasses.replace(raid, **{name: items[:i] + items[i + 1:]}))


def shrink(case: Case, still_fails, max_steps: int = 3000) -> Case:
    """The simplest case found, by greedy steps, for which still_fails(case) is true.
    still_fails must say no to a candidate the core would refuse: a smaller
    failure has to be a battle the core accepts, or it's a different failure."""
    steps = 0
    progress = True
    while progress and steps < max_steps:
        progress = False
        for candidate in _smaller(case):
            steps += 1
            if still_fails(candidate):
                case = candidate
                progress = True
                break
            if steps >= max_steps:
                break
    return case
