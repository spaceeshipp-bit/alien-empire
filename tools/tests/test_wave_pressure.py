"""tools/wave_pressure.py: the stage gates, and the drafts waiting to become stages."""
import copy
import json
from pathlib import Path

import pytest

import config_tool
import stages as stage_rules
import wave_pressure

REPO = Path(__file__).resolve().parents[2]
DRAFTS = sorted((REPO / "docs" / "drafts").glob("*.json"))


@pytest.fixture(scope="module")
def data():
    return config_tool.load_balance()


def stage(data, sid):
    return next(s for s in data["stages"]["stages"] if s["id"] == sid)


def test_landfall_01_still_ends_with_14_lives(data):
    result, _ = wave_pressure.playthrough(data, stage(data, "landfall_01"))
    assert (result.outcome, result.lives) == ("cleared", 14)


def test_new_towers_are_the_ones_no_earlier_stage_allows(data):
    shipped = data["stages"]["stages"]
    assert wave_pressure.new_towers(shipped[0], []) == []
    assert wave_pressure.new_towers(shipped[1], shipped[:1]) == ["flak_battery"]


def test_a_later_stage_without_a_new_tower_must_need_them_all(data):
    shipped = data["stages"]["stages"]
    assert wave_pressure.needed_towers(shipped[0], []) == []
    assert wave_pressure.needed_towers(shipped[1], shipped[:1]) == ["flak_battery"]
    assert wave_pressure.needed_towers(shipped[3], shipped[:3]) == shipped[3]["towers"]


def test_bosses_leaked_counts_only_bosses(data):
    s = stage(data, "landfall_04")
    _result, commands = wave_pressure.playthrough(data, s)
    assert wave_pressure.bosses_leaked(data, s, commands) == (0, 2), "though Chimes leak"
    assert wave_pressure.bosses_leaked(data, s, []) == (2, 2)
    assert wave_pressure.bosses_leaked(data, stage(data, "landfall_01"), []) == (0, 0)


def test_boss_waves_have_their_own_target(data):
    s = stage(data, "landfall_04")
    assert [r.number for r in wave_pressure.pressure(data, s) if r.boss] == [7, 12]


def test_without_covers_skipping_and_every_swap(data):
    s = stage(data, "landfall_02")
    variants = wave_pressure.without(s, "flak_battery")
    assert set(variants) == {"skipped", "as pulse_turret", "as plasma_torch", "as railgun"}
    assert all(p["tower"] != "flak_battery" for order in variants.values() for p in order)
    assert len(variants["as railgun"]) == len(s["reference_layout"]) > len(variants["skipped"])


def test_nudged_scales_packs_but_not_lone_aliens(data):
    s = copy.deepcopy(stage(data, "landfall_01"))
    out = wave_pressure.nudged(s, -25, 0, 110)
    assert s == stage(data, "landfall_01"), "the stage itself must not change"
    assert (out["credits"], out["clean_wave_credits"]) == (s["credits"] - 25, 0)
    for before, after in zip(s["waves"], out["waves"]):
        for a, b in zip(before["groups"], after["groups"]):
            assert b["count"] == (1 if a["count"] == 1 else (a["count"] * 110 + 50) // 100)


def test_a_stage_whose_new_tower_does_not_matter_fails(data, capsys):
    """landfall_01 with a Flak Battery on offer that the reference builder never needs."""
    s = copy.deepcopy(stage(data, "landfall_01"))
    first = copy.deepcopy(s)
    s["towers"] = [*s["towers"], "flak_battery"]
    assert not wave_pressure.report(data, s, earlier=[first])
    assert "should matter" in capsys.readouterr().out


def test_a_tower_the_sim_cannot_run_stops_the_playthrough(data, capsys, monkeypatch):
    monkeypatch.setattr(wave_pressure.sim_cases, "SUPPORTED_TOWER_ABILITIES", frozenset())
    s = copy.deepcopy(stage(data, "landfall_01"))
    s["towers"] = [*s["towers"], "sensor_beacon"]
    assert wave_pressure.report(data, s)
    out = capsys.readouterr().out
    assert "Waiting on the sim to run sensor_beacon" in out and "Reference playthrough" not in out


@pytest.mark.parametrize("path", DRAFTS, ids=lambda p: p.stem)
def test_drafts_fit_the_config(data, path):
    """A draft moves into stages.json unchanged, so it must already pass the
    schema and the map rules, and its id must not be a shipped stage's."""
    draft = json.loads(path.read_text(encoding="utf-8"))["stage"]
    assert draft["id"] == path.stem
    assert draft["id"] not in [s["id"] for s in data["stages"]["stages"]]
    together = {**data, "stages": {"stages": [*data["stages"]["stages"], draft]}}
    assert config_tool.validate_balance(together) == []
    enemies = {e["id"]: e for e in data["enemies"]["enemies"]}
    assert stage_rules.check_stages([draft], enemies, {t["id"] for t in data["towers"]["towers"]}) == []
