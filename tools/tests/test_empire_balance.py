"""The balance tools for the empire game: the model must be the game, and the measurements must run.

Findings live in docs/BALANCE.md. These tests guard the tools, and the few results that are
properties of the rules and not tuning: a target the numbers miss today is reported by
`tools/empire_balance_world.py targets`, not failed here, until the owner's rules settle.
"""
import shutil
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import empire_balance as fights
import empire_balance_world as world
from empire_balance_model import FULL, Rules, grow, tdiv


@pytest.fixture(scope="module")
def rules() -> Rules:
    return Rules()


@pytest.mark.skipif(shutil.which("godot") is None, reason="needs godot on PATH")
def test_the_model_is_the_game():
    """400 random fights and every economy curve, to the last integer, in the real GDScript."""
    assert fights.agree(400, seed=1) == []


def test_integer_helpers():
    assert tdiv(-7, 2) == -3 and tdiv(7, 2) == 3
    assert grow(100, 14200, 2) == 201  # 100 -> 142 -> 201.64, truncated at each step in thousandths


def test_solver_finds_a_known_game():
    rows, cols, value, gap = fights.solve([[0, -1, 1], [1, 0, -1], [-1, 1, 0]], rounds=6000)
    assert abs(value) < 0.02 and gap < 0.05
    assert all(abs(p - 1 / 3) < 0.05 for p in rows + cols)


def test_armies_use_the_same_supply(rules):
    pool = fights.armies(rules, 58, rules.unit_ids, 4)
    assert len(pool) > 100
    assert all(58 - 5 <= rules.supply_of(a) <= 58 for a in pool)
    assert all(a.get("breacher_titan", 0) <= 1 for a in pool)


def test_no_fight_is_random(rules):
    army, home = fights.mixed(rules, 9, 58), fights.mixed(rules, 9, 40)
    first, second = rules.battle(army, 9, home, 9), rules.battle(army, 9, home, 9)
    assert (first["breach"], first["fallen"], first["their_fallen"]) == (second["breach"], second["fallen"], second["their_fallen"])


def test_splitting_a_march_never_beats_sending_it_whole(rules):
    """An exploit check: the same troops in two marches must not do better than in one."""
    for level in (5, 9, 13):
        limit = rules.supply_limit(level)
        home = fights.mixed(rules, level, limit)
        for percent in (120, 150, 200):
            army = fights.mixed(rules, level, limit * percent // 100)
            whole = rules.battle(army, level, home, level)
            half = {u: n // 2 for u, n in army.items() if n // 2}
            first = rules.battle(half, level, home, level)
            left = {u: n - first["their_fallen"].get(u, 0) for u, n in home.items()}
            second = rules.battle(half, level, left, level, hits_taken=1)
            assert max(first["base_damage_bp"], second["base_damage_bp"]) <= whole["base_damage_bp"]


def test_a_one_unit_attack_is_not_a_hit_and_kills_nothing(rules):
    for level in (2, 9, 15):
        one = rules.battle({"trooper_squad": 1}, level, fights.mixed(rules, level, rules.supply_limit(level)), level)
        assert not one["won"] and one["their_fallen"] == {}
        assert rules.units["trooper_squad"]["supply"] * 2 < rules.supply_limit(level)


def test_bonuses_stay_inside_the_pool(rules):
    """Build prompt: full to +30%, half to +90%, nothing beyond: at most +60%."""
    assert rules.pool(3000) == 3000 and rules.pool(9000) == 6000 and rules.pool(50000) == 6000
    notes = max(b["attack_bp"] + b["defense_bp"] for b in rules.c["boosts"])
    commander = max(c["passive"]["max_bp"] for c in rules.c["commanders"]["list"])
    assert rules.pool(notes + commander) <= 6000


def test_loot_share_follows_the_build_prompt(rules):
    assert rules.loot_share_bp(9, 9, "total") == FULL
    assert rules.loot_share_bp(9, 9, "partial") == 3000
    assert rules.loot_share_bp(5, 10, "total") == 15000  # punching up, capped at +50%
    # Hitting down: the build prompt says 20% a level past the free 2; D-055 departs from it (29%) to meet the farming target, provisionally.
    down = FULL - 3 * rules.c["modifiers"]["loot_down_per_level_bp"]
    assert rules.loot_share_bp(10, 5, "total") == down   # 3 levels past the free 2, first hit
    assert rules.loot_share_bp(10, 5, "total", hits_before=2) == down * rules.c["modifiers"]["repeat_loot_bp"][2] // FULL
    assert rules.loot_share_bp(15, 3, "total") >= 1000 * 3000 // FULL


def test_the_fight_report_runs(rules):
    out = fights.report(steps=2, quick=True)
    assert {row["unit"] for row in out["units"]} == set(rules.unit_ids)
    for game in out["field_game"] + out["base_game"]:
        assert game["gap"] < 0.1, "the mixed strategy hasn't settled"
    assert all(row["scouted_net"] >= row["blind_net"] for row in out["scouting"])


def test_the_population_is_repeatable_and_protects_new_players(rules):
    table = world.thresholds(rules)
    first = world.population(rules, players=40, days=10, seed=5, table=table)
    again = world.population(rules, players=40, days=10, seed=5, table=table)
    assert first == again
    assert first["protected_players_hit"] == 0
    day = first["marks"][10]
    assert day["12 hours"]["progress"] >= day["30 minutes"]["progress"]


def test_config_changes_can_be_tried_without_editing_the_file(rules):
    changed = world.with_changes(["base_defense.level_growth_bp=10600"])
    assert changed.c["base_defense"]["level_growth_bp"] == 10600
    assert rules.c["base_defense"]["level_growth_bp"] == Rules().c["base_defense"]["level_growth_bp"]
