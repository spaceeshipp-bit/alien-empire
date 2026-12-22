"""Raids (D-044): the reference model's rules one by one, the spec builder, the
config checks and the sample bases' balance. Core against model: check_sim_native.py."""
import copy
import dataclasses
import json

import pytest

import config_tool as ct
import raid_sim
import raids
import sim_cases
from reference import raid_model, sim_model

GOLDEN = ct.REPO / "sim" / "tests" / "golden"
SWARM, ARMORED, SHIELDED, AIR, CLOAKED, TITAN = range(6)
# 50 mt a tick, 100 points a hit once a second, 1 tile of range, and HP to spare.
WALKER = sim_cases.Unit(10**7, 0, 0, 1000, False, SWARM, 1, 0, 10_000, 100, 1000, 10_000, False)
PEACEFUL = dataclasses.replace(WALKER, range_mt=0)
GUN = sim_cases.Tower(1, 1000, 100, 5000, 0, 10000, 0, (10000,) * 6, 0)
SENDS = sim_cases.KINDS["deploy"]


def play(units, *, army=None, garrison=(), towers=(), posts=(), walls=(), deploys=None, core_hp=10**6, length=10_000,
         max_ticks=3600, lanes=1, ticks=None, core_row=None, **rules):
    """A raid down straight lanes 10 tiles apart. Returns the result and, tick by tick, what trace() saw."""
    fields = dict(versus_bp=((10000,) * 6,) * 6, tower_hp_x100=(30_000,) * len(towers), tower_hp_growth_bp=14_500,
                  wall_hp_x100=10**8, wall_hold_ticks=40, garrison_interval_ticks=20)
    raid = sim_cases.Raid(
        units=tuple(units), rules=sim_cases.RaidRules(**{**fields, **rules}), core_col=0,
        core_row=length // 1000 if core_row is None else core_row, core_hp_x100=core_hp, towers=tuple(posts), walls=tuple(walls),
        garrison=tuple(garrison), army=tuple(army or (1,) + (0,) * (len(units) - 1)), supply_limit=1000)
    routes = tuple(sim_cases.Lane(((500 + 10_000 * i, 0), (500 + 10_000 * i, length)), ((500 + 10_000 * i, 0), (500 + 10_000 * i, length)))
                   for i in range(lanes))
    case = sim_cases.Case(
        name="raid", config_hash="0" * 64, config_version=1, enemies=(), battle_id="raid", seed=1, max_ticks=max_ticks, lanes=routes,
        groups=(), towers=tuple(towers), lives=1, raid=raid,
        commands=tuple(sim_cases.Command(t, SENDS, -1, 0, 0, -1, u, lane) for t, u, lane in (deploys or [(0, 0, 0)])))
    seen = []

    def look(_tick, s):
        seen.append(copy.deepcopy({"attackers": s["attackers"], "guards": s["guards"], "posts": s["posts"],
                                   "barriers": s["barriers"], "core": s["core"]}))

    return raid_model.run(dataclasses.replace(case, max_ticks=ticks or max_ticks), look), seen


def test_an_attacker_walks_to_the_core_and_brings_it_down():
    # The Core's center is half a tile past the lane's end, so a 1-tile range reaches it from 9500,
    # after the move of tick 189. With no target a unit looks every 5 ticks: on tick 190, at 9550.
    result, seen = play([WALKER], core_hp=30_000)
    assert seen[-1]["attackers"][0].distance == 9550
    assert (result.outcome, result.ticks, result.core_hp_x100) == ("breached", 190 + 2 * 20 + 1, 0)


def test_the_three_ways_a_raid_ends():
    assert play([PEACEFUL], max_ticks=100)[0].outcome == "timed_out"
    killer = dataclasses.replace(GUN, damage_x100=10**8, range_mt=100_000)
    post = [sim_cases.BaseTower(0, 5, 5, 1, 0)]
    assert play([WALKER], towers=[killer], posts=post)[0].outcome == "repelled"
    # One unit still undeployed: the attacker could go on, so the raid does.
    waiting = play([WALKER], towers=[killer], posts=post, army=(2,), max_ticks=50)[0]
    assert (waiting.outcome, waiting.attackers_left) == ("timed_out", 1)


def test_deploying_more_than_the_army_is_refused():
    result, seen = play([PEACEFUL], army=(2,), deploys=[(0, 0, 0), (0, 0, 0), (3, 0, 0)], max_ticks=10)
    assert (result.spawned, result.refused, len(seen[-1]["attackers"])) == (2, 1, 2)


def test_a_wall_holds_each_unit_once():
    # 10,000 mt at 50 a tick, held 40 ticks at 5000.
    _, seen = play([PEACEFUL], walls=[(0, 5000)], ticks=250)
    where = [s["attackers"][0].distance for s in seen]
    assert where.count(5000) == 41  # it arrives on one move and misses the next 40
    assert where[139:142] == [5000, 5050, 5100]
    # An air unit passes over it.
    _, seen = play([dataclasses.replace(PEACEFUL, air=True, class_index=AIR)], walls=[(0, 5000)], ticks=250)
    assert [s["attackers"][0].distance for s in seen].count(5000) == 1


def test_a_falling_wall_lets_its_units_go():
    # Range 1 tile: it starts on the wall at 4000 and hits every 20 ticks, so the third hit, 40 ticks later, brings it down.
    _, seen = play([dataclasses.replace(WALKER, siege=False)], walls=[(0, 5000)], wall_hp_x100=30_000, wall_hold_ticks=1000, ticks=200)
    down = next(i for i, s in enumerate(seen) if s["barriers"][0].hp == 0)
    assert seen[down]["attackers"][0].distance == 5000 and seen[down + 1]["attackers"][0].distance == 5050


def test_only_a_siege_unit_stands_for_a_tower_and_does_its_own_share():
    post = [sim_cases.BaseTower(0, 1, 5, 1, 0)]  # 1 tile beside the lane
    quiet = dataclasses.replace(GUN, damage_x100=0, shots_per_s_x100=0, range_mt=0)
    walker = dataclasses.replace(WALKER, range_mt=2000)
    _, seen = play([walker], towers=[quiet], posts=post, tower_hp_x100=(10**8,), ticks=165)
    assert seen[-1]["attackers"][0].distance == 165 * 50 and seen[-1]["posts"][0].hp < 10**8
    siege = dataclasses.replace(walker, siege=True, structure_bp=30_000)
    _, seen = play([siege], towers=[quiet], posts=post, tower_hp_x100=(60_000,), ticks=190)
    hits = [i for i, s in enumerate(seen) if i and s["posts"][0].hp < seen[i - 1]["posts"][0].hp]
    assert [seen[i]["posts"][0].hp for i in hits] == [30_000, 0]  # 100 points x3, twice
    assert seen[hits[0]]["attackers"][0].distance == seen[hits[1]]["attackers"][0].distance
    assert seen[-1]["attackers"][0].distance > seen[hits[1]]["attackers"][0].distance


def test_units_come_before_towers_except_for_a_siege_unit():
    post = [sim_cases.BaseTower(0, 1, 9, 1, 0)]
    quiet = dataclasses.replace(GUN, shots_per_s_x100=0, range_mt=0, damage_x100=0)
    for siege, first in ((False, raid_model.UNIT), (True, raid_model.TOWER)):
        shooter = dataclasses.replace(WALKER, range_mt=3000, siege=siege)
        _, seen = play([shooter, PEACEFUL], garrison=[1], towers=[quiet], posts=post, tower_hp_x100=(10**8,), ticks=170)
        assert seen[-1]["attackers"][0].aim[0] == first


def test_the_cycle_scales_unit_damage():
    # An armored target with armor 150: 100 x 1.5, less 60%, is 60.
    cycle = [[10000] * 6 for _ in range(6)]
    cycle[SWARM][ARMORED] = 15_000
    guard = dataclasses.replace(PEACEFUL, class_index=ARMORED, armor=150)
    _, seen = play([WALKER, guard], garrison=[1], versus_bp=tuple(map(tuple, cycle)), ticks=120)
    lost = {10**7 - s["guards"][0].hp for s in seen if s["guards"]}
    assert min(lost - {0}) == 6000


def test_the_garrison_comes_out_one_by_one_onto_the_threatened_lane():
    # Lane 1's attacker started 50 ticks sooner, so it's closer. Out they come on ticks 0, 20 and 40.
    _, seen = play([PEACEFUL], army=(2,), garrison=[0, 0, 0], lanes=2, deploys=[(0, 0, 1), (50, 0, 0)], ticks=60)
    assert [len(seen[t]["guards"]) for t in (0, 19, 20, 39, 40, 59)] == [1, 1, 2, 2, 3, 3]
    assert {g.lane for g in seen[-1]["guards"]} == {1}
    # Neither can shoot, so they walk to meet each other, at 50 a tick each, and stop level.
    _, seen = play([PEACEFUL], garrison=[0], ticks=120)
    assert (seen[98]["attackers"][0].distance, seen[98]["guards"][0].distance) == (4950, 5050)
    assert all(s["guards"][0].distance == s["attackers"][0].distance for s in seen[100:])


def test_an_aegis_lends_its_shield_only_nearby():
    aegis = dataclasses.replace(PEACEFUL, aura_radius_mt=2000, aura_shield_x100=5000, speed_mtps=500)
    _, seen = play([PEACEFUL, aegis], army=(1, 1), deploys=[(0, 0, 0), (0, 1, 0)], ticks=100)
    shields = [s["attackers"][0].shield for s in seen]
    assert shields[0] == 5000 and seen[0]["attackers"][1].shield == 0  # not on itself
    gap = [abs(s["attackers"][0].y - s["attackers"][1].y) for s in seen]
    assert all((s == 5000) == (g <= 2000) for s, g in zip(shields, gap)) and 0 in shields


def test_a_ghost_turns_one_tower_off_and_back_on():
    ghost = dataclasses.replace(PEACEFUL, disable_reach_mt=1500, disable_ticks=100)
    gun = dataclasses.replace(GUN, shots_per_s_x100=2000, range_mt=100_000)
    posts = [sim_cases.BaseTower(0, 1, 3, 1, 0), sim_cases.BaseTower(0, 1, 8, 1, 0)]
    _, seen = play([ghost], towers=[gun], posts=posts, ticks=180)
    hp = [10**7] + [s["attackers"][0].hp for s in seen]
    took = [a - b for a, b in zip(hp, hp[1:])]
    start = took.index(1000)  # one gun left
    assert took[:start] == [2000] * start and took[start:start + 100] == [1000] * 100
    assert took[start + 100:] == [2000] * (len(took) - start - 100)  # and it never does it again


def test_a_fallen_tower_is_silent():
    gun = dataclasses.replace(GUN, shots_per_s_x100=2000, range_mt=100_000)
    _, seen = play([dataclasses.replace(WALKER, range_mt=2000)], towers=[gun], posts=[sim_cases.BaseTower(0, 1, 3, 1, 0)],
                   tower_hp_x100=(1,), ticks=100)
    down = next(i for i, s in enumerate(seen) if s["posts"][0].hp == 0)
    assert seen[down]["attackers"][0].hp == seen[-1]["attackers"][0].hp < 10**7


def test_tower_hp_grows_by_level():
    rules = sim_cases.RaidRules((), (30_000,), 14_500, 1, 0, 1)
    assert [raid_model.tower_hp(rules, 0, level) for level in (1, 2, 3)] == [30_000, 43_500, 63_075]


# The config, the spec builder and the checks

@pytest.fixture()
def data():
    return ct.load_balance()


def test_units_start_from_their_aliens(data):
    bundle = ct.make_bundle(data)
    aliens = {e["id"]: e for e in data["enemies"]["enemies"]}
    for u in data["raids"]["units"]:
        unit, alien = sim_cases.resolve_unit(bundle, u), aliens[u["alien"]]
        assert unit.hp_x100 == max(1, alien["hp_x100"] * u["pvp"]["hp_bp"] // 10000)
        assert (unit.armor, unit.air) == (alien["armor"], alien["movement"] == "air")


def test_the_cycle_is_the_build_prompts(data):
    beats = {"swarm": "cloaked", "cloaked": "shielded", "shielded": "air", "air": "armored", "armored": "swarm"}
    for a, row in data["raids"]["versus"].items():
        for b, rating in row.items():
            want = "weak" if a == "titan" or beats.get(b) == a else "strong" if beats.get(a) == b else "neutral"
            assert rating == want, (a, b)


@pytest.mark.parametrize("change, says", [
    (lambda r: r["units"][0].update(alien="ghost"), "unknown alien"),
    (lambda r: r["towers"]["hp_x100"].pop("railgun"), "must name every tower"),
    (lambda r: r["bases"][0]["walls"].append({"lane": "west", "at_mt": 99_999}), "isn't on lane"),
    (lambda r: r["bases"][0]["towers"].append(dict(r["bases"][0]["towers"][0])), "two towers on one tile"),
    (lambda r: r["bases"][0].update(nexus_level=1), "more than 10 towers"),
    (lambda r: r["bases"][0]["towers"][0].update(tile=[0, 1]), "on a lane"),
    (lambda r: r["bases"][0]["garrison"][0].update(unit="ghost"), "unknown unit"),
    (lambda r: r["attack_plans"][0]["deployments"][0].update(count=2), "at most 1 breacher_titan"),
    (lambda r: r["attack_plans"][0].update(nexus_level=1), "over the limit"),
    (lambda r: r["attack_plans"][0]["deployments"][0].update(lane="north"), "unknown lane"),
])
def test_config_checks(data, change, says):
    change(data["raids"])
    errors = ct.validate_balance(data)
    assert any(says in e for e in errors), errors


@pytest.mark.parametrize("change, says", [
    (lambda s: None, ""),
    (lambda s: s["commands"][0]["args"].update(unit="ghost"), "isn't in the army"),
    (lambda s: s["commands"][0]["args"].update(lane="north"), "unknown lane"),
    (lambda s: s["commands"].reverse(), "tick order"),
    (lambda s: s["commands"][0].update(type="sell"), "deploy"),
    (lambda s: s["army"].update(nexus_level=0), "over the limit"),
    (lambda s: s["army"]["units"].append(dict(s["army"]["units"][0])), "twice"),
    (lambda s: s.update(max_ms=180_050), "longer than a raid"),
    (lambda s: s["base"]["lanes"][0].pop("air"), "'air' is a required property"),
])
def test_spec_checks(tmp_path, change, says):
    spec = ct.load_json(GOLDEN / "scenarios" / "g07_raid.json")
    change(spec)
    path = tmp_path / "raid.json"
    path.write_text(json.dumps(spec), encoding="utf-8")
    errors = ct.validate_battle_file(path, ct.load_json(GOLDEN / "config_bundle.json"), ct.schema_registry())
    assert any(says in e for e in errors) if says else errors == []


def test_a_plan_becomes_an_army_and_commands():
    plan = {"nexus_level": 2, "deployments": [
        {"unit": "a", "count": 2, "lane": "x", "at_ms": 100, "interval_ms": 1000}, {"unit": "b", "count": 1, "lane": "y", "at_ms": 0, "interval_ms": 0},
        {"unit": "a", "count": 1, "lane": "y", "at_ms": 100, "interval_ms": 0}]}
    assert raids.plan_army(plan) == {"nexus_level": 2, "units": [{"unit": "a", "count": 3}, {"unit": "b", "count": 1}]}
    assert [(c["tick"], c["args"]["unit"], c["args"]["lane"]) for c in raids.plan_commands(plan)] == [
        (0, "b", "y"), (2, "a", "x"), (2, "a", "y"), (22, "a", "x")]


def test_every_sample_base_falls_to_a_plan_and_not_to_a_careless_army():
    assert raid_sim.main(["--check"]) == 0


def test_the_pve_model_and_the_raid_model_share_a_version():
    fx = (ct.REPO / "sim" / "native" / "src" / "core" / "fx.h").read_text(encoding="utf-8")
    assert f"SIM_VERSION = {sim_model.MODEL_SIM_VERSION};" in fx
