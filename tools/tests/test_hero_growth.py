"""The model behind docs/HERO_ENHANCEMENT.md keeps its promises: what is certain is certain, and more hours don't run away."""
import random

import hero_growth as model


def test_experience_is_the_games() -> None:
    assert model.experience(1) == 0
    assert model.experience(2) == 100
    assert 18_000 < model.experience(15) < 19_500


def test_a_hero_is_certain_by_the_promised_call() -> None:
    p = {**model.PROPOSAL, "chance_bp": 0}
    run = model.play(4, 400, random.Random(1), p)
    calls = p["sure_first"] + (model.HEROES - model.FIRST - 1) * p["sure"]
    assert len(run["came"]) == model.HEROES - model.FIRST
    assert run["calls"] >= calls


def test_the_same_seed_gives_the_same_player() -> None:
    assert model.play(12, 200, random.Random(3), model.PROPOSAL) == model.play(12, 200, random.Random(3), model.PROPOSAL)


def test_twelve_hours_stay_within_reach_of_four() -> None:
    calls = {hours: sum(model.play(hours, 182, random.Random(seed), model.PROPOSAL)["calls"] for seed in range(50)) for hours in (4, 12)}
    assert calls[4] < calls[12] < 1.5 * calls[4]
