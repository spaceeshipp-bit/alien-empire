"""tools/balance_sim.py: what it measures, and how it treats towers the sim can't run yet."""
import pytest

import balance_sim
import config_tool

ALL_ABILITIES = frozenset({"slow", "reveal", "mark"})


@pytest.fixture(scope="module")
def data():
    return config_tool.load_balance()


@pytest.fixture
def stub(monkeypatch):
    """Replaces the slow measuring; records what was asked for."""
    asked = []

    def measure(_data, tower_id, klass, reveal=""):
        asked.append((tower_id, klass, reveal))
        return (50.0 if tower_id == "plasma_torch" else 10.0), False

    monkeypatch.setattr(balance_sim, "measure", measure)
    return asked


def test_every_tower_gets_the_same_credits_and_fits(data):
    for tower in data["towers"]["towers"]:
        if tower["damage_x100"] == 0:
            continue
        assert balance_sim.BUDGET % tower["cost_credits"] == 0, tower["id"]
        for air in (False, True):
            commands = balance_sim._commands(tower, balance_sim.BUDGET, air, "")
            assert len(commands) == balance_sim.BUDGET // tower["cost_credits"]


def test_a_real_measurement_ranks_the_torch_over_the_railgun_on_swarms(data):
    torch = balance_sim.share_killed(data, "plasma_torch", "swarm", 1000)
    rail = balance_sim.share_killed(data, "railgun", "swarm", 1000)
    assert torch >= balance_sim.HELD > rail


def test_a_denser_stream_lets_more_through(data):
    assert balance_sim.share_killed(data, "pulse_turret", "swarm", 6000) > balance_sim.share_killed(
        data, "pulse_turret", "swarm", 400)


def test_measured_value_is_near_the_paper_number(data):
    """A Pulse Turret deals 20 a second per 100 credits; against Swarmers, which
    have no armor, what it holds can't stray far from that."""
    value, at_limit = balance_sim.measure(data, "pulse_turret", "swarm")
    assert 15 < value < 30 and not at_limit


def test_unsupported_towers_wait(data, stub, monkeypatch):
    monkeypatch.setattr(balance_sim.sim_cases, "SUPPORTED_TOWER_ABILITIES", frozenset())
    value = balance_sim.table(data).value
    assert value["shielded"]["ion_disruptor"] == balance_sim.WAITING
    # Nothing reveals yet, so only the Torch, which hits unrevealed aliens, is measured on cloaked ones.
    assert value["cloaked"]["pulse_turret"] == balance_sim.WAITING
    assert isinstance(value["cloaked"]["plasma_torch"], float)
    assert value["swarm"]["flak_battery"] is None
    assert "ion_disruptor" not in {tid for tid, _k, _r in stub}


def test_supported_towers_are_measured_with_no_code_change(data, stub, monkeypatch):
    monkeypatch.setattr(balance_sim.sim_cases, "SUPPORTED_TOWER_ABILITIES", ALL_ABILITIES)
    value = balance_sim.table(data).value
    assert isinstance(value["shielded"]["ion_disruptor"], float)
    assert ("pulse_turret", "cloaked", "sensor_beacon") in stub
    assert ("pulse_turret", "swarm", "") in stub, "the beacon only helps against cloaked aliens"
    assert not any(v == balance_sim.WAITING for row in value.values() for v in row.values())


def test_best_matchups_come_from_the_counter_chart(data):
    assert balance_sim.best_matchups(data) == {
        "pulse_turret": ["cloaked"],  # Strong against nothing: where nobody else is Strong
        "plasma_torch": ["swarm"],
        "railgun": ["armored", "titan"],
        "ion_disruptor": ["shielded"],
        "flak_battery": ["air"],
    }


def test_check_names_the_winner(data):
    row = {"pulse_turret": 12.0, "plasma_torch": 10.0, "railgun": 5.0, "ion_disruptor": balance_sim.WAITING, "flak_battery": 9.0}
    result = balance_sim.Table({klass: dict(row) for klass in balance_sim.FORMATIONS})
    verdicts = {(t, k): v for t, k, v in balance_sim.check(data, result)}
    assert verdicts["pulse_turret", "cloaked"] == "wins"
    assert verdicts["plasma_torch", "swarm"].startswith("loses to pulse_turret")
    assert verdicts["ion_disruptor", "shielded"] == balance_sim.WAITING


def test_check_exit_code_follows_the_verdicts(monkeypatch, capsys):
    def table(_data):
        return balance_sim.Table({klass: {t: 1.0 for t in ("pulse_turret", "plasma_torch", "railgun", "ion_disruptor", "flak_battery")}
                                  for klass in balance_sim.FORMATIONS})
    monkeypatch.setattr(balance_sim, "table", table)
    assert balance_sim.main(["--check"]) == 1, "a tie isn't a win"
    assert balance_sim.main([]) == 0, "without --check it only reports"
    assert "RESULT: FAIL" in capsys.readouterr().out
