#!/usr/bin/env python3
"""Wave pressure for each PvE stage, and a playthrough with its reference layout.

The build prompt's measure (Difficulty): required damage per second = the wave's
HP / (its spawn time + time in the kill zone), compared with what the player's
credits can buy. Read for M1 as M1.md's M1-F says:
- a wave's HP is every alien's HP and shield, scaled by the wave;
- the kill zone is the stretch of each route within range of the towers that
  can hit that alien, among those the credits could have bought by the wave's
  start: the stage's reference layout, built in order, at level 1. A wave's
  time in it is the HP-weighted mean over its groups;
- what credits can buy: every credit the player has had by the wave's start
  (the starting credits plus the kill credits of every earlier wave) times the
  best damage per second per credit the stage's towers get against the wave's
  aliens, worked out with the sim's own damage pipeline and HP-weighted;
- targets: 0.4 to 0.6 on the early waves (1 to 3), 0.8 to 1.0 on the last and
  about 1.1 on a boss wave (one with a Titan). Only the early ones are gated:
  the formula reads low on the rest of a stage that is hard to play (D-035, D-047).

The playthrough plays the stage through the reference model (an exact twin of
the sim, D-028) with the builder the battle screen's --autoplay uses: the
reference layout in order, then upgrades in the same order, one command a tick
whenever the credits allow.

The gates for every stage (D-035, D-043): the early waves are in their target,
the reference builder clears with 10 to 16 of 20 lives, a build of Pulse Turrets
only loses, and every tower the stage introduces (one no earlier stage allows)
matters: the best build without it loses, or keeps at least 5 lives fewer. A
later stage that introduces none must need every tower it allows the same way.
A stage with bosses also has its reference builder destroy every one (D-047).
A stage that needs a tower the sim can't run yet reports its pressure only.

    python3 tools/wave_pressure.py                 # report every stage
    python3 tools/wave_pressure.py --check         # exit 1 if a stage misses a gate
    python3 tools/wave_pressure.py --robust        # also play each stage with credits, bonus and pack size nudged
    python3 tools/wave_pressure.py --stage ID      # one stage only
    python3 tools/wave_pressure.py --draft FILE    # a draft stage outside the config (docs/drafts/), after the shipped ones
    python3 tools/wave_pressure.py --tune          # search starting credits and a kill-credit scale for the targets
"""
from __future__ import annotations

import argparse
import copy
import dataclasses
import json
import math
import sys
from pathlib import Path

import config_tool
import sim_cases
import stages
from reference import sim_model

EARLY_WAVES = 3
EARLY_TARGET = (0.4, 0.6)
LAST_TARGET = (0.8, 1.0)
BOSS_TARGET = (1.0, 1.2)
BOSS_CLASS = "titan"
# The gates --check enforces (D-035): the reference builder clears with this
# many lives left, and a builder with only Pulse Turrets loses, so counters matter.
REFERENCE_LIVES = (10, 16)
ONLY_TOWER = "pulse_turret"
# A tower matters when the best build without it keeps at least this many
# lives fewer than the reference builder, or loses (D-043).
NEW_TOWER_LIVES = 5
# --robust: every combination of these nudges must clear.
ROBUST_CREDITS = (-25, 0, 25)
ROBUST_CLEAN = (0, 15, 30)
ROBUST_PACKS = (90, 100, 110)  # percent


@dataclasses.dataclass
class WaveReport:
    number: int
    hp: float
    spawn_s: float
    kill_zone_s: float
    required_dps: float
    credits: float
    dps_per_credit: float
    ratio: float
    target: tuple[float, float] | None
    boss: bool = False

    @property
    def ok(self) -> bool:
        return self.target is None or self.target[0] <= self.ratio <= self.target[1]


def _covered_length(points: list, towers: list[tuple[int, int, int]]) -> float:
    """mt of the path within reach of at least one (x, y, range) tower."""
    covered = 0.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        length = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(length // 50))
        for k in range(steps):
            f = (k + 0.5) / steps
            x, y = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
            if any((x - tx) ** 2 + (y - ty) ** 2 <= r * r for tx, ty, r in towers):
                covered += length / steps
    return covered


def _context(data: dict, stage: dict, kill_scale: float = 1.0):
    bundle = config_tool.make_bundle(data)
    enemies = {e["id"]: e for e in data["enemies"]["enemies"]}
    index = {e["id"]: i for i, e in enumerate(sim_cases.bundle_enemies(bundle))}
    towers = {t["id"]: t for t in data["towers"]["towers"]}
    resolved = {tid: sim_cases.resolve_tower(bundle, towers[tid]) for tid in stage["towers"]}
    resolved_enemies = {eid: sim_cases.resolve_enemy(e, index) for eid, e in enemies.items()}
    upgrades, rules = sim_cases.bundle_rules(bundle)
    return bundle, enemies, resolved, resolved_enemies, upgrades, rules


def _hittable(tower: sim_cases.Tower, enemy: sim_cases.Enemy, revealed: bool = False) -> bool:
    hidden = enemy.class_index == sim_model.CLOAKED and not revealed
    return tower.rating_bp[enemy.class_index] > 0 and (not hidden or tower.unrevealed_bp > 0)


def revealers(data: dict) -> set[str]:
    """The towers that reveal cloaked aliens."""
    return {t["id"] for t in data["towers"]["towers"] if any(a["type"] == "reveal" for a in t["abilities"])}


def pressure(data: dict, stage: dict, credits: int | None = None, kill_scale: float = 1.0) -> list[WaveReport]:
    """The pressure of each wave. credits and kill_scale override the stage's
    starting credits and scale every kill credit, for --tune."""
    _bundle, enemies, towers, resolved_enemies, upgrades, rules = _context(data, stage)
    lanes = {lane["id"]: lane for lane in stage["lanes"]}
    layout = [(place["tower"], place["tile"]) for place in stage["reference_layout"]]
    banked = float(stage["credits"] if credits is None else credits)
    reports = []
    waves = stage["waves"]
    for w, wave in enumerate(waves):
        hp_bp = stages.wave_scale_bp(stage["hp_growth_bp"], w)
        credits_bp = stages.wave_scale_bp(stage["credit_growth_bp"], w)
        total_hp = 0.0
        weighted_zone = 0.0
        credit_seconds = 0.0  # credits needed for 1 second of the damage the wave asks for, summed by HP
        spawn_end = 0.0
        earned = 0.0
        built, spent = [], 0
        for tid, tile in layout:
            spent += towers[tid].cost_credits
            if spent > banked:
                break
            built.append((tid, tile))
        # Once the layout has a tower that reveals, cloaked aliens count as revealed.
        revealed = any(tid in revealers(data) for tid, _tile in built)
        for group in wave["groups"]:
            enemy, resolved = enemies[group["enemy"]], resolved_enemies[group["enemy"]]
            hp = (max(1, enemy["hp_x100"] * hp_bp // 10000) + enemy["shield_x100"]) / 100.0 * group["count"]
            total_hp += hp
            spawn_end = max(spawn_end, (group["offset_ms"] + (group["count"] - 1) * group["interval_ms"]) / 1000.0)
            route = lanes[group["lane"]]["air" if enemy["movement"] == "air" else "ground"]
            reach = [(tile[0] * 1000 + 500, tile[1] * 1000 + 500, sim_model.level_range(towers[tid], upgrades, 1))
                     for tid, tile in built if _hittable(towers[tid], resolved, revealed)]
            zone_s = _covered_length(route, reach) / enemy["speed_mtps"]
            weighted_zone += zone_s * hp
            best = 0.0
            for tower in towers.values():
                if not _hittable(tower, resolved, revealed):
                    continue
                _, hull = sim_model.hit_result(tower.damage_x100, tower.rating_bp[resolved.class_index],
                                               resolved.class_index == sim_model.CLOAKED and not revealed,
                                               tower.unrevealed_bp, 0,
                                               tower.shield_mult_bp, enemy["armor"], tower.pierce_bp, rules)
                best = max(best, hull / 100.0 * tower.shots_per_s_x100 / 100.0 / tower.cost_credits)
            credit_seconds += hp / best if best > 0 else math.inf
            earned += enemy["kill_credits_x100"] * kill_scale * credits_bp / 10000 / 100.0 * group["count"]
        zone = weighted_zone / total_hp
        required = total_hp / (spawn_end + zone) if spawn_end + zone > 0 else math.inf
        per_credit = total_hp / credit_seconds if credit_seconds > 0 else 0.0
        affordable = banked * per_credit
        boss = any(enemies[g["enemy"]]["class"] == BOSS_CLASS for g in wave["groups"])
        if w < EARLY_WAVES:
            target = EARLY_TARGET
        elif boss:
            target = BOSS_TARGET
        elif w == len(waves) - 1:
            target = LAST_TARGET
        else:
            target = None
        reports.append(WaveReport(w + 1, total_hp, spawn_end, zone, required, banked, per_credit,
                                  required / affordable if affordable > 0 else math.inf, target, boss))
        banked += earned
    return reports


def playthrough(data: dict, stage: dict, seed: int = 1, only: str = "",
                order: list[dict] | None = None) -> tuple[sim_model.Result, list[dict]]:
    """The stage played by the battle screen's --autoplay builder, through the
    reference model. Returns the result and the commands it sent. With only,
    every tower in the layout is that tower instead; with order, that layout is
    built instead of the stage's."""
    bundle = config_tool.make_bundle(data)
    spec = stages.build_spec(stage, seed)
    towers = {t["id"]: t for t in data["towers"]["towers"]}
    fu = data["towers"]["field_upgrades"]
    layout = [(place["tile"], only or place["tower"]) for place in (stage["reference_layout"] if order is None else order)]
    plan: list[tuple[str, list[int], str]] = [("place", tile, tower) for tile, tower in layout]
    for tile, tower in layout:
        for _ in range(fu["max_level"] - 1):
            plan.append(("upgrade", tile, tower))
    up = sim_cases.bundle_rules(bundle)[0]
    resolved = {tid: sim_cases.resolve_tower(bundle, towers[tid]) for _tile, tid in layout}
    index = {t["id"]: i for i, t in enumerate(sim_cases.bundle_towers(bundle))}
    levels: dict[tuple[int, int], int] = {}
    step = [0]

    def builder(tick: int, credits: int) -> list:
        """The next item of the plan, once the credits cover it: one command a tick."""
        if step[0] >= len(plan):
            return []
        kind, tile, tower_id = plan[step[0]]
        key = tuple(tile)
        cost = resolved[tower_id].cost_credits * 100 if kind == "place" else sim_model.upgrade_cost(
            resolved[tower_id], up, levels[key])
        if credits < cost:
            return []
        step[0] += 1
        levels[key] = levels.get(key, 0) + 1
        return [sim_cases.Command(tick, 1 if kind == "place" else 2, index[tower_id] if kind == "place" else -1, key[0], key[1])]

    result = sim_model.run(sim_cases.case_from_spec(bundle, spec), bot=builder)
    names = {i: tid for tid, i in index.items()}
    commands = [{"tick": c.tick, "type": "place" if c.kind == 1 else "upgrade",
                 "args": {"tower": names[c.tower_index], "tile": [c.col, c.row]} if c.kind == 1 else {"tile": [c.col, c.row]}}
                for c in result.bot_commands]
    return result, commands


def new_towers(stage: dict, earlier: list[dict]) -> list[str]:
    """The towers this stage introduces: those no earlier stage allows. The
    first stage teaches the basics, so it introduces none."""
    known = {tid for other in earlier for tid in other["towers"]}
    return [tid for tid in stage["towers"] if tid not in known] if earlier else []


def needed_towers(stage: dict, earlier: list[dict]) -> list[str]:
    """The towers this stage must need: the ones it introduces, or all of them if
    it's a later stage that introduces none."""
    return new_towers(stage, earlier) or (list(stage["towers"]) if earlier else [])


def bosses_leaked(data: dict, stage: dict, commands: list[dict]) -> tuple[int, int]:
    """(bosses that reach the Core, bosses in all) when these commands play the
    stage. Lives change nothing on the field, so it's played again with lives to
    spare and a leak cost that sets the bosses apart."""
    apart = 100_000
    strict = copy.deepcopy(data)
    bosses = set()
    for enemy in strict["enemies"]["enemies"]:
        if enemy["class"] == BOSS_CLASS:
            enemy["leak_lives"] = apart
            bosses.add(enemy["id"])
    total = sum(g["count"] for wave in stage["waves"] for g in wave["groups"] if g["enemy"] in bosses)
    spec = {**stages.build_spec(stage, 1), "commands": commands, "lives": apart * (total + 1)}
    result = sim_model.run(sim_cases.case_from_spec(config_tool.make_bundle(strict), spec))
    return result.leaked_lives // apart, total


def unsupported(data: dict, stage: dict) -> list[str]:
    """The towers and aliens in this stage that the sim can't run yet."""
    _bundle, enemies, towers, resolved_enemies, _upgrades, _rules = _context(data, stage)
    used = {g["enemy"] for wave in stage["waves"] for g in wave["groups"]}
    return sorted([tid for tid, t in towers.items() if not t.supported]
                  + [eid for eid in used if not resolved_enemies[eid].supported])


def without(stage: dict, tower: str) -> dict[str, list[dict]]:
    """The reference layout without one tower: its places skipped, or given to
    each other tower the stage allows. Every variant spends what it saves on
    the rest of the plan sooner."""
    layout = stage["reference_layout"]
    out = {"skipped": [p for p in layout if p["tower"] != tower]}
    for other in stage["towers"]:
        if other != tower:
            out[f"as {other}"] = [{**p, "tower": other} if p["tower"] == tower else p for p in layout]
    return out


def nudged(stage: dict, credits: int, clean: int, pack_pct: int) -> dict:
    """The stage with its starting credits moved, another clean-wave bonus, and
    every group of two or more scaled (rounded half up)."""
    out = copy.deepcopy(stage)
    out["credits"] += credits
    out["clean_wave_credits"] = clean
    for wave in out["waves"]:
        for group in wave["groups"]:
            if group["count"] > 1:
                group["count"] = max(1, (group["count"] * pack_pct + 50) // 100)
    return out


def robustness(data: dict, stage: dict) -> list[tuple[tuple[int, int, int], sim_model.Result]]:
    """The reference builder's result on every nudged version of the stage."""
    keys = [(c, b, p) for c in ROBUST_CREDITS for b in ROBUST_CLEAN for p in ROBUST_PACKS]
    return [(key, playthrough(data, nudged(stage, *key))[0]) for key in keys]


def _ending(stage: dict, result: sim_model.Result) -> str:
    return (f"{result.outcome} at {result.ticks / 20:.0f} s, {result.lives} of {stage['lives']} lives, "
            f"{result.kills} kills, {result.leaked} leaks")


def report(data: dict, stage: dict, strict_last: bool = False, earlier: list[dict] | None = None,
           robust: bool = False) -> bool:
    ok = True
    missing = unsupported(data, stage)
    print(f"Stage {stage['id']}: {stage['credits']} starting credits, {len(stage['waves'])} waves")
    print(" wave      HP  spawn s  zone s  needs dps   credits  dps/credit  ratio  target")
    for r in pressure(data, stage):
        target = f"{r.target[0]:.1f}-{r.target[1]:.1f}" if r.target else ""
        last = r.number == len(stage["waves"])
        gated = strict_last or not (last or r.boss)
        flag = "" if r.ok else ("  << out of target" if gated else "  (reported, not gated: D-035)")
        ok = ok and (r.ok or not gated)
        print(f" {r.number:4d} {r.hp:7.0f} {r.spawn_s:8.1f} {r.kill_zone_s:7.1f} {r.required_dps:10.1f} "
              f"{r.credits:9.0f} {r.dps_per_credit:11.3f} {r.ratio:6.2f}  {target}{flag}")
    if missing:
        print(f"Waiting on the sim to run {', '.join(missing)}: no playthrough yet")
        return ok
    result, commands = playthrough(data, stage)
    upgrades = sum(1 for c in commands if c["type"] == "upgrade")
    print(f"Reference playthrough: {_ending(stage, result)}; {len(commands) - upgrades} towers and {upgrades} upgrades")
    low, high = REFERENCE_LIVES
    if result.outcome != "cleared" or not low <= result.lives <= high:
        print(f"  << the reference builder should clear with {low} to {high} lives left")
        ok = False
    through, bosses = bosses_leaked(data, stage, commands)
    if bosses:
        print(f"Bosses: {bosses - through} of {bosses} destroyed")
        if through:
            print("  << the reference builder should destroy every boss")
            ok = False
    only, _ = playthrough(data, stage, only=ONLY_TOWER)
    print(f"{ONLY_TOWER} only: {_ending(stage, only)}")
    if only.outcome == "cleared":
        print(f"  << {ONLY_TOWER} alone shouldn't clear the stage: counters must matter")
        ok = False
    for tower in needed_towers(stage, earlier or []):
        best = -1
        for name, order in without(stage, tower).items():
            other, _ = playthrough(data, stage, order=order)
            print(f"Without {tower} ({name}): {_ending(stage, other)}")
            best = max(best, other.lives if other.outcome == "cleared" else 0)
        if best > result.lives - NEW_TOWER_LIVES:
            print(f"  << {tower} should matter here: the best build without it keeps {best} lives")
            ok = False
    if robust:
        runs = robustness(data, stage)
        cleared = [r for _key, r in runs if r.outcome == "cleared"]
        in_band = [r for r in cleared if low <= r.lives <= high]
        print(f"Robustness: {len(cleared)} of {len(runs)} nudged versions clear, {len(in_band)} with {low} to {high} lives; "
              f"lives from {min(r.lives for _k, r in runs)} to {max(r.lives for _k, r in runs)}")
        for key, r in runs:
            if r.outcome != "cleared":
                print("  << {:+d} credits, clean bonus {}, packs at {}%: ".format(*key) + _ending(stage, r))
                ok = False
    return ok


def tune(data: dict, stage: dict) -> None:
    """Starting credits and a kill-credit scale that put the early and last waves
    in their targets, closest to the middle of each target."""
    best = None
    for credits in range(100, 1501, 25):
        for scale_x8 in range(4, 81):
            scale = scale_x8 / 8.0
            reports = pressure(data, stage, credits, scale)
            if not all(r.ok or r.boss for r in reports):
                continue
            miss = sum((r.ratio - sum(r.target) / 2) ** 2 for r in reports if r.target and not r.boss)
            if best is None or miss < best[0]:
                best = (miss, credits, scale)
    if best is None:
        print(f"{stage['id']}: no starting credits and kill-credit scale meet every target; change the waves")
        return
    _, credits, scale = best
    print(f"{stage['id']}: starting credits {credits}, kill credits x{scale:.2f}")
    for e in data["enemies"]["enemies"]:
        print(f"  {e['id']}: kill_credits_x100 {e['kill_credits_x100']} -> {round(e['kill_credits_x100'] * scale / 50) * 50}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="exit 1 if a wave misses its target or the playthrough loses")
    parser.add_argument("--robust", action="store_true", help="also play nudged versions of each stage; every one must clear")
    parser.add_argument("--stage", default="", help="only this stage")
    parser.add_argument("--draft", type=Path, action="append", default=[], help="a draft stage file, checked after the shipped stages")
    parser.add_argument("--tune", action="store_true", help="search credits that meet the targets")
    args = parser.parse_args(argv)
    data = config_tool.load_balance()
    all_stages = list(data["stages"]["stages"])
    all_stages += [json.loads(path.read_text(encoding="utf-8"))["stage"] for path in args.draft]
    if args.stage and args.stage not in [s["id"] for s in all_stages]:
        parser.error(f"no stage {args.stage}")
    ok = True
    for i, stage in enumerate(all_stages):
        if args.stage and stage["id"] != args.stage:
            continue
        if args.tune:
            tune(data, stage)
            continue
        ok = report(data, stage, earlier=all_stages[:i], robust=args.robust) and ok
    if args.check:
        print("RESULT: " + ("PASS" if ok else "FAIL"))
        return 0 if ok else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
