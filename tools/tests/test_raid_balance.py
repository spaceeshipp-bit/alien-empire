"""The raid balance simulator: its draws, its fair swaps and what it counts. The
raids themselves run in the C++ core, which check_sim_native.py checks."""
import copy
import json
import random
import shutil

import pytest

import config_tool as ct
import raid_balance as rb
import raids

BUNDLE = ct.make_bundle(ct.load_balance())
PART = BUNDLE["data"]["raids"]
# No limits but the Breacher's, whatever raids.json says.
FREE = copy.deepcopy(PART)
for u in FREE["units"]:
    u["max_per_army"] = 1 if u["id"] == rb.BREACHER else 0
UNITS = {u["id"]: u for u in FREE["units"]}
FORKS = next(b for b in PART["bases"] if b["id"] == "twin_forks")

needs_compiler = pytest.mark.skipif(not any(map(shutil.which, ("g++", "clang++"))), reason="needs a C++ compiler")


@pytest.fixture(scope="module")
def core():
    return rb.build_core()


def played(outcome="breached", ticks=1200, **values):
    fields = dict.fromkeys(("core_hp_x100", "towers_down", "walls_down", "held", "disabled", "garrison_lost", "garrison_left",
                            "garrison_until", "garrison_out", "lost", "left"), 0)
    return rb.Played(outcome=outcome, ticks=ticks, **{**fields, **values})


@pytest.mark.parametrize("base", PART["bases"], ids=lambda b: b["id"])
def test_every_army_drawn_fits_the_base_and_the_draw_repeats(base):
    drawn = rb.armies(PART, base, 30, 1)
    assert drawn == rb.armies(PART, base, 30, 1) != rb.armies(PART, base, 30, 2)
    for army in drawn:
        assert raids.army_errors(PART, raids.plan_army(army["plan"]), "army") == []


def test_limits_on_a_unit_hold_across_the_block_and_the_rest():
    part = copy.deepcopy(PART)
    for unit in part["units"]:
        unit["max_per_army"] = unit["max_per_army"] or 3
    for army in rb.armies(part, FORKS, 40, 1):
        assert raids.army_errors(part, raids.plan_army(army["plan"]), "army") == []


def test_only_the_block_differs_between_a_samples_armies():
    drawn = [a for a in rb.armies(FREE, FORKS, 2, 1) if a["sample"] == 1]
    assert [a["block"] for a in drawn] == list(UNITS)
    rests = [a["plan"]["deployments"][:-1 - (len(rb.fill(UNITS, a["block"], 15, {})) - 1)] for a in drawn]
    assert all(r == rests[0] for r in rests)
    # Half the samples have a Breacher in the rest, and then the block can't be another.
    assert all(a["block"] != rb.BREACHER for a in rb.armies(PART, FORKS, 2, 1) if a["breacher"])


def test_a_block_is_filled_up_with_trooper_squads():
    assert rb.fill(UNITS, "hornet_gunship", 15, {}) == {"hornet_gunship": 3, "trooper_squad": 1}
    assert rb.fill(UNITS, "trooper_squad", 15, {}) == {"trooper_squad": 7}
    assert rb.fill(UNITS, rb.BREACHER, 15, {}) == {rb.BREACHER: 1}
    assert rb.fill(UNITS, rb.BREACHER, 15, {rb.BREACHER: 1}) == {"trooper_squad": 7}
    limited = {**UNITS, "trooper_squad": {**UNITS["trooper_squad"], "max_per_army": 5}}
    assert rb.fill(limited, "trooper_squad", 15, {"trooper_squad": 3}) == {"trooper_squad": 2}


def test_the_rest_leaves_no_supply_a_unit_could_use():
    for i in range(50):
        rest = rb.draw_rest(random.Random(i), UNITS, 31, i % 2 == 0)
        assert 30 <= sum(UNITS[u]["supply"] * n for u, n in rest.items()) <= 31


def test_contribution_is_the_win_rate_over_the_best_swap():
    def row(block, breacher, won):
        return {"block": block, "breacher": breacher}, played("breached" if won else "repelled")

    rows = [row("a", False, w) for w in (1, 1, 1, 0)] + [row("b", False, w) for w in (1, 1, 0, 0)] + [row("c", False, w) for w in (0, 0, 0, 0)]
    rows += [row("b", True, 1), row("c", True, 0)]
    found = rb.contributions(rows, False)
    assert {u: (v["win"], v["contributes"]) for u, v in found.items()} == {"a": (0.75, 0.25), "b": (0.5, -0.25), "c": (0.0, -0.75)}
    assert rb.contributions(rows, True)["b"] == {"win": 1.0, "contributes": 1.0, "alone": 1.0}
    # a and b both win twice, and once only a does.
    assert [v["alone"] for v in found.values()] == [0.25, 0.0, 0.0]


def test_without_a_breacher_the_others_are_compared_among_themselves():
    rows = [({"block": b, "breacher": False}, played("breached" if w else "repelled"))
            for b, wins in (("a", (1, 0, 0, 0)), ("b", (1, 1, 0, 0)), (rb.BREACHER, (1, 1, 1, 0))) for w in wins]
    assert {u: v["contributes"] for u, v in rb.contributions(rows, False).items()} == {"a": -0.25, "b": 0.25, rb.BREACHER: 0.25}


@needs_compiler
def test_the_core_plays_a_plan_as_the_reference_model_does(core):
    import raid_sim
    plan = PART["attack_plans"][0]
    [mine] = rb.play_all(core, BUNDLE, [plan])
    result = raid_sim.play(BUNDLE, plan)
    assert (mine.outcome, mine.ticks) == (result.outcome, result.ticks)
    assert mine.towers_down > 0 and mine.garrison_out == 1 + 5 * PART["garrison_interval_ms"] // 50


@needs_compiler
def test_walls_and_disabling_are_counted_and_can_be_taken_away(core):
    plan = {"id": "p", "base": "long_gallery", "nexus_level": 6, "deployments": [
        {"unit": "ghost_infiltrator", "count": 3, "lane": "gallery", "at_ms": 0, "interval_ms": 1000}]}
    [usual] = rb.play_all(core, BUNDLE, [plan])
    [open_lane] = rb.play_all(core, rb.without_walls(BUNDLE), [plan])
    [quiet] = rb.play_all(core, rb.without_disabling(BUNDLE), [plan])
    assert usual.held == 3 and open_lane.held == 0
    assert usual.disabled > 0 and quiet.disabled == 0
    assert FORKS["walls"], "the bundle itself is untouched"


@needs_compiler
def test_answers_come_back_in_the_order_asked_and_a_report_is_printed(core, capsys):
    plans = [a["plan"] for a in rb.armies(PART, FORKS, 3, 1)]
    assert rb.play_all(core, BUNDLE, plans) == [rb.play_all(core, BUNDLE, [p])[0] for p in plans]
    result = rb.measure(BUNDLE, core, 4)
    assert set(result) == {b["id"] for b in PART["bases"]}
    assert all(r["careless_wins"] == [] for r in result.values())
    rb.report(result)
    text = capsys.readouterr().out
    assert "Base twin_forks" in text and "ghost_infiltrator" in text and "plan forks_escort: breached" in text


def test_a_raids_file_that_doesnt_validate_is_refused(tmp_path):
    bad = tmp_path / "raids.json"
    bad.write_text(json.dumps({**ct.load_balance()["raids"], "garrison_interval_ms": 0}))
    with pytest.raises(SystemExit, match="garrison_interval_ms"):
        rb.load_bundle(bad)
