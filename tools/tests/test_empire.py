"""The empire config's rules (tools/empire_rules.py). The game rules themselves
are tested in client/empire/empire_tests.gd."""
import copy

import pytest

import config_tool as ct

DATA = ct.load_balance()


def errors(change):
    data = copy.deepcopy(DATA)
    change(data["empire"])
    return ct.validate_balance(data)


def test_the_shipped_config_is_fine():
    assert errors(lambda part: None) == []


@pytest.mark.parametrize("change, wanted", [
    (lambda p: p["units"].pop(), "exactly the units"),
    (lambda p: p["units"][0].update(building="castle"), "unknown building castle"),
    (lambda p: p["units"][0].update(building_level=99), "above max_level"),
    (lambda p: p["units"][0]["cost"].update(alloy=0, energy=0), "costs nothing"),
    (lambda p: p["units"].append(copy.deepcopy(p["units"][0])), "listed twice"),
    (lambda p: p["buildings"].pop(), "missing buildings"),
    (lambda p: p["buildings"][1].update(unlock_nexus=99), "doesn't exist"),
    (lambda p: p["buildings"][1].update(max_count=40), "slots can't hold"),
    (lambda p: p["start"]["buildings"].append("command_nexus"), "can't start with that many"),
    (lambda p: p["start"]["buildings"].append("airfield"), "can't start with that many"),
    (lambda p: p["start"]["units"].update(dragon=1), "unknown unit dragon"),
    (lambda p: p["start"]["resources"].update(alloy=999_999), "more alloy"),
    (lambda p: p["base_defense"]["order"].append("sensor_beacon"), "same towers"),
    (lambda p: p["fight"]["breach"]["partial"].update(loot_bp=9000), "must grow"),
    (lambda p: p["fight"]["defender_wounded_bp"].update(max=10_001), "max <= 10000"),
    (lambda p: p["march"].update(min_s=9000), "march.min_s"),
    (lambda p: p["rivals"].update(think_min_s=9999), "think_min_s"),
    (lambda p: p["rivals"]["temperaments"][0].update(gather=100), "more than 100%"),
    (lambda p: p["map"].update(land_radius=200), "past the edge"),
    (lambda p: p["map"]["canyons"][1].update(x=150, radius=60), "room to walk"),
    (lambda p: p["map"]["canyons"][0]["bridges"].append(12), "from 0 to 11"),
    (lambda p: p["map"]["citadels"].pop(), "war_voice and ward_voice"),
    (lambda p: p["commanders"]["list"][0]["passive"].update(max_bp=1500), "14% limit"),
    (lambda p: p["rift"].update(boss_stage="nowhere"), "unknown stage nowhere"),
    (lambda p: p["lab"]["bp_by_level"].pop(), "one entry a level"),
    (lambda p: p["veterans"].update(ranks=26), "marathon_strength_bp"),
    (lambda p: p["honors"].update(day_pays_bp=[4000, 6000, 10000]), "never rise"),
])
def test_what_the_rules_catch(change, wanted):
    assert any(wanted in e for e in errors(change)), errors(change)


def test_decimals_and_unknown_fields_are_refused():
    assert errors(lambda p: p.update(surprise=1))
    assert errors(lambda p: p["economy"].update(alloy_per_hour=1.5))
