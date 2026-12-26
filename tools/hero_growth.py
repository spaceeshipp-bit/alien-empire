#!/usr/bin/env python3
"""How long heroes take to win and to grow: the numbers of docs/HERO_ENHANCEMENT.md. A proposal, nothing of it is in the game.

    python3 tools/hero_growth.py            # the tables of the proposal
    python3 tools/hero_growth.py --json

What a day brings is measured in the real rules with tools/hero_income.gd (the test player of tools/empire_pace.gd,
45 days) and kept in MEASURED. After day 45 the last days repeat; the Rift's boss levels come once each. What a call
does, what stars cost and how a student learns is the PROPOSAL, for the owner to judge.
"""
from __future__ import annotations

import argparse
import json
import random
import statistics
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parents[1]
CONFIG = json.loads((REPO / "config/balance/empire.json").read_text())
HEROES, FIRST = 14, 3  # all of them, and those every colony starts with
NEVER = 10**6

# goal: share of the days from day 5 on with a guild goal done; wins: the same with two or more wins over worthy foes;
# wars: a week, with 200 points or more, once wars have begun; from: the day the first one is over; bosses: the days
# Rift level 5, 10, 15... is first cleared; leader: the main hero's level at the end of each day; xp: the experience
# that hero earned on each day until it knew everything, later days as the days before.
MEASURED: dict[int, dict[str, Any]] = {
    4: {  # two colonies
        "goal": 0.65,
        "wins": 0.76,
        "wars": 1.2,
        "from": 24,
        "bosses": [1, 1, 2, 12, 22],
        "nexus": [4, 4, 5, 5, 6, 6, 6, 6, 7, 7, 7, 8, 8, 8, 8, 8, 9, 9, 9, 9, 10, 10, 10, 10, 10, 10, 10, 10, 10,
            10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11, 11, 11, 12],
        "leader": [7, 8, 8, 8, 9, 10, 10, 10, 11, 11, 11, 12, 12, 12, 12, 13, 13, 13, 13, 13, 14, 14, 14, 15],
        "xp": [1486, 484, 516, 380, 768, 444, 444, 544, 827, 512, 512, 1027, 600, 600, 600, 900, 988, 708, 708, 708,
            868, 1326, 836],
    },
    12: {  # one colony
        "goal": 0.93,
        "wins": 0.98,
        "wars": 1.3,
        "from": 24,
        "bosses": [1, 1, 2, 6, 11, 37],
        "nexus": [4, 5, 6, 7, 7, 8, 8, 9, 9, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11, 11, 11, 11, 12, 12, 12, 12,
            12, 12, 12, 12, 12, 12, 12, 12, 12, 13],
        "leader": [7, 9, 10, 11, 11, 12, 13, 13, 14, 14, 15],
        "xp": [1963, 1201, 1390, 1522, 1248, 1839, 1464, 2296, 1732, 1732, 2708, 2052],
    },
}

PROPOSAL: dict[str, Any] = {
    "goal": 1,                   # beacons for the day's first guild goal
    "wins": 1,                   # for the day's second win over a worthy foe
    "war": 3,                    # for a war with 200 points or more...
    "wars_a_week": 2,            # ...twice a week at most
    "boss": 2,                   # for each boss level of the Rift, the first time
    "chance_bp": 400,            # that the hero called for comes at once
    "sure": 25,                  # the call at which it comes for certain
    "sure_first": 10,            # the same for a colony's first new hero
    "shards": 4,                 # from every call that brings nobody
    "shards_all": 6,             # from every call when all fourteen are there
    "stars": [20, 40, 80, 120],  # shards for the second, third, fourth and fifth star
    "behind": 2,                 # a student learns what the leader earns until this many levels behind
}


def experience(level: int) -> int:
    """From level 1 to this one."""
    out, step = 0, CONFIG["commanders"]["xp_base"]
    for _ in range(level - 1):
        out += step
        step = step * CONFIG["commanders"]["xp_growth_bp"] // 10000
    return out


def of_day(row: list[int], day: int) -> int:
    return row[min(day, len(row)) - 1]


def beacons(has: dict[str, Any], day: int, rng: random.Random, p: dict[str, Any], guild: bool = True) -> int:
    out = p["wins"] if day >= 3 and rng.random() < has["wins"] else 0
    if guild:
        out += p["goal"] if day >= 3 and rng.random() < has["goal"] else 0
        out += p["war"] if day >= has["from"] and rng.random() < min(has["wars"], p["wars_a_week"]) / 7 else 0
    return out + p["boss"] * has["bosses"].count(day)


def play(hours: int, days: int, rng: random.Random, p: dict[str, Any], study: bool = False, guild: bool = True) -> dict[str, Any]:
    """Calls as soon as there is a beacon, gives shards to one hero after another, and always has a student."""
    has = MEASURED[hours]
    came: list[int] = []         # the days new heroes came
    stars: list[int] = []        # the days a star was bought, one hero after another
    lead = [1, 1]                # the days the other heroes joined, the student first
    learned = [0, 0]             # and their experience
    ready: list[int] = []        # how many days each of them was behind
    tries = shards = calls = 0
    costs = [cost for _ in range(HEROES) for cost in p["stars"]]
    for day in range(1, days + 1):
        for _ in range(beacons(has, day, rng, p, guild)):
            calls += 1
            if len(came) == HEROES - FIRST:
                shards += p["shards_all"]
            else:
                tries += 1
                if rng.random() * 10000 < p["chance_bp"] or tries >= (p["sure"] if came else p["sure_first"]):
                    tries = 0
                    came.append(day)
                    lead.append(day)
                    learned.append(0)
                else:
                    shards += p["shards"]
            while len(stars) < len(costs) and shards >= costs[len(stars)]:
                shards -= costs[len(stars)]
                stars.append(day)
        if len(ready) < len(lead):
            nexus = of_day(has["nexus"], day)
            learned[len(ready)] += of_day(has["xp"], day) + (24 * (2 + nexus) if study and nexus >= 8 else 0)
            if learned[len(ready)] >= experience(max(of_day(has["leader"], day) - p["behind"], 1)):
                ready.append(day)
    return {"came": came, "stars": stars, "calls": calls, "ready": ready}


def reached(runs: list[dict], what: str, index: int) -> str:
    """The day in the middle of all players, and the one by which nine in ten are there."""
    days = sorted(run[what][index] if len(run[what]) > index else NEVER for run in runs)
    return " to ".join("never" if day == NEVER else f"day {day}" for day in (days[len(days) // 2], days[len(days) * 9 // 10]))


def report(runs: int = 1000, days: int = 900) -> dict[str, Any]:
    p = PROPOSAL
    luck = 1 - p["chance_bp"] / 10000
    out: dict[str, Any] = {
        "chance to have the hero by call": {n: 100 if n >= p["sure"] else round(100 * (1 - luck**n)) for n in (1, 5, 10, 17, 24, 25)},
        "calls a hero, on average": round(sum(luck**n for n in range(p["sure"])), 1),
        "shards for all stars of one hero": sum(p["stars"]),
        "players": {},
    }
    for hours, has in MEASURED.items():
        rng = random.Random(hours)
        all_runs = [play(hours, days, rng, p) for _ in range(runs)]
        studied = [play(hours, days, rng, p, study=True) for _ in range(runs)]
        alone = [play(hours, days, rng, p, guild=False) for _ in range(runs)]
        half = [play(hours, 182, rng, p) for _ in range(runs)]
        steady = has["xp"][-1]
        out["players"][hours] = {
            "beacons a week, over six months": round(statistics.mean(run["calls"] for run in half) / 26, 1),
            "beacons in the first two weeks": round(statistics.mean(play(hours, 14, rng, p)["calls"] for _ in range(runs))),
            "first new hero": reached(all_runs, "came", 0),
            "third new hero": reached(all_runs, "came", 2),
            "sixth new hero": reached(all_runs, "came", 5),
            "all 14": reached(all_runs, "came", HEROES - FIRST - 1),
            "all 14 without a guild": reached(alone, "came", HEROES - FIRST - 1),
            "main hero 3 stars": reached(all_runs, "stars", 1),
            "main hero 5 stars": reached(all_runs, "stars", 3),
            "three heroes 5 stars": reached(all_runs, "stars", 11),
            "all 14 at 5 stars": reached(all_runs, "stars", HEROES * 4 - 1),
            "both other first heroes caught up": reached(all_runs, "ready", 1),
            "all 14 caught up": reached(all_runs, "ready", HEROES - 2),
            "all 14 caught up, with study": reached(studied, "ready", HEROES - 2),
            "a new student to level 5, 10, 13, in days": [round(experience(level) / steady, 1) for level in (5, 10, 13)],
            "the same with study": [round(experience(level) / (steady + 24 * (2 + has["nexus"][-1])), 1) for level in (5, 10, 13)],
            "heroes after 7, 30, 90 days": [statistics.median(FIRST + sum(day <= n for day in run["came"]) for run in half) for n in (7, 30, 90)],
            "heroes after six months": statistics.median(FIRST + len(run["came"]) for run in half),
            "of them at 5 stars": statistics.median(len(run["stars"]) // 4 for run in half),
        }
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--json", action="store_true")
    as_json = parser.parse_args().json
    out = report()
    if as_json:
        print(json.dumps(out, indent=2))
        return
    players = out.pop("players")
    for what, value in out.items():
        print(f"{what}: {value}")
    for hours, player in players.items():
        print(f"\n{hours} hours a day (half of all players to nine in ten)")
        for what, value in player.items():
            print(f"  {what}: {value}")


if __name__ == "__main__":
    main()
