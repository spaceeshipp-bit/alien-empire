#!/usr/bin/env python3
"""A second line of progress that builders don't gate: what each candidate adds at 1, 4, 8 and 12 hours a day.

    python3 tools/empire_balance_hours.py            # the table for days 7, 14, 30 and 60, and the checks
    python3 tools/empire_balance_hours.py --json

Nothing here is in the game yet. It is a model of three lines, to choose numbers before anything is built:

  research     the build prompt's Research Lab: one queue of its own, time and resources, inside the soft-capped pool
  guild tech   the build prompt's clan tech, paid with honours (earned by fighting) and idle resources, inside the pool
  veterans     not in the build prompt: an army rank paid with honours, outside the pool, bounded by one number

What goes in is measured in the real game (docs/BALANCE.md, section 0c) or marked as an assumption below.
Every number is provisional. The fights at the end use the same resolver model that is checked against the GDScript.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import empire_balance as fights
import empire_balance_model as model
from empire_balance_model import FULL, Rules

HOURS = (1, 4, 8, 12)
DAYS = (7, 14, 30, 60)

# --- what is measured ------------------------------------------------------------
# Wins per hour of play against something at least 70% as strong as the player, in week one, when there are such
# targets to find: 5.1 a day at 1 hour, 11.5 at 4, 22.3 at 8, 30.4 at 12 (one to four seeds each).
WORTHY_WINS_PER_HOUR_X10 = 28
# Nexus level on days 7, 14, 30 and 60. It is nearly the same at every playtime, which is the problem.
NEXUS = {1: (6, 8, 10, 12), 4: (7, 9, 11, 13), 8: (8, 10, 12, 13), 12: (9, 11, 12, 13)}
# An assumption, not measured: a player who is paid for worthy fights keeps finding them after week one.
# Today they fall to about one a day from week three, because nothing pays for them.

# --- the proposal (all provisional) ------------------------------------------------
PROPOSAL: dict[str, Any] = {
    "honours": {
        "per_win": 10,               # a win against a rival's base, camp, convoy, gate or siege line at least 70% as strong
        "worthy_bp": 7000,
        "lost_costs": 15,            # an attack lost to such a foe; never below the season's starting rank
        "day_steps": [10, 30],       # wins of the day paid in full, then at the next rate, then at the last
        "day_pays_bp": [10000, 6000, 4000],
        "from_nexus": 5,
    },
    "veterans": {
        "ranks": 25,
        "bp_per_rank": 200,          # attack and health of the player's troops, outside the pool
        "cost_first": 60,
        "cost_step": 30,             # rank n costs 60 + 30 x (n - 1) honours
        "season_s": 30 * 86400,
        "season_keeps_bp": 5000,     # at a season's end the rank halves
    },
    "guild_tech": {
        "lines": 2,                  # arms (attack) and bulwark (defense), into the pool
        "levels": 15,
        "bp_per_level": 200,
        "honours_first": 100,
        "honours_step": 30,
        "cost_h": 6,                 # hours of the member's own production a level, from stores or from loot that didn't fit
    },
    "research": {
        "nodes": 12,                 # three in each of the prompt's four branches
        "levels": 10,                # node level n needs Research Lab 2n (build prompt), so 7 at most while the top is 15
        "bp_per_level": 100,
        "time_first_s": 4 * 3600,
        "cost_first_h": 16,          # hours of a Nexus 2 colony's production
        "growth_bp": 13500,          # build prompt
    },
    "marathon_strength_bp": 15000,   # the most a 12-hour player's strength may be of a 4-hour player's: the owner's to confirm
}


def pool(bonus_bp: int, rules: Rules) -> int:
    return rules.pool(bonus_bp)


def honours_a_day(hours: int, lost_share_bp: int = 1000) -> int:
    """Honours from a day's play: worthy wins, each paid by the day's taper, less what lost attacks cost."""
    h = PROPOSAL["honours"]
    fought = hours * WORTHY_WINS_PER_HOUR_X10 * 100  # in thousandths of a fight
    lost = fought * lost_share_bp // FULL
    wins = fought - lost
    total, before = 0, 0
    for step, pays in zip(h["day_steps"] + [10 ** 9], h["day_pays_bp"]):
        part = max(min(wins, step * 1000) - before, 0)
        total += part * h["per_win"] * pays // FULL
        before = step * 1000
    return max((total - lost * h["lost_costs"]) // 1000, 0)


def rank_for(honours: int, first: int, step: int, most: int) -> int:
    rank = 0
    while rank < most and honours >= first + step * rank:
        honours -= first + step * rank
        rank += 1
    return rank


def cost_of_rank(rank: int, first: int, step: int) -> int:
    return sum(first + step * n for n in range(rank))


def veteran_rank(hours: int, day: int, lost_share_bp: int = 1000) -> int:
    """Rank on a day, with the season's halving every 30 days."""
    v, h = PROPOSAL["veterans"], PROPOSAL["honours"]
    start = 4  # about the day Nexus 5 comes
    season = v["season_s"] // 86400
    rank, banked = 0, 0
    for d in range(start, day):
        if d > start and d % season == 0:
            rank = rank * v["season_keeps_bp"] // FULL
            banked = cost_of_rank(rank, v["cost_first"], v["cost_step"])
        banked += honours_a_day(hours, lost_share_bp)
        rank = rank_for(banked, v["cost_first"], v["cost_step"], v["ranks"])
    return rank


def tech_level(hours: int, day: int) -> int:
    """Level of each of the two lines, honours spread evenly."""
    t = PROPOSAL["guild_tech"]
    total = honours_a_day(hours) * max(day - 4, 0)
    return rank_for(total // t["lines"], t["honours_first"], t["honours_step"], t["levels"])


def research_level(nexus: int) -> int:
    """Node level the Research Lab allows; the Lab is as high as the Nexus from Nexus 5 (others first)."""
    return min(nexus // 2, PROPOSAL["research"]["levels"])


def research_plan(rules: Rules) -> dict[str, Any]:
    """Time on the one queue and resources, to bring all nodes to each level."""
    r = PROPOSAL["research"]
    made_2 = rules.per_hour("alloy", 2) + rules.per_hour("energy", 2)
    rows = []
    for level in range(1, 8):
        nexus = level * 2
        made = rules.per_hour("alloy", nexus) + rules.per_hour("energy", nexus)
        cost = model.grow(r["cost_first_h"] * made_2, r["growth_bp"], level - 1)
        rows.append({"node_level": level, "needs_lab": nexus, "hours_each": round(model.grow(r["time_first_s"], r["growth_bp"], level - 1) / 3600, 1),
                     "cost_each": cost, "cost_each_in_hours_of_production_then": round(cost / made, 1),
                     "all_nodes_days_on_the_queue": round(r["nodes"] * model.grow(r["time_first_s"], r["growth_bp"], level - 1) / 86400, 1),
                     "all_nodes_hours_of_production": round(r["nodes"] * cost / made, 1)})
    return {"levels": rows}


def table(rules: Rules) -> list[dict[str, Any]]:
    """For each day and playtime: what each line gives, and strength against the 4-hour player.
    Strength here is one side's multiplier on attack (and, for veterans, health): the armies are the same size."""
    p = PROPOSAL
    out = []
    for i, day in enumerate(DAYS):
        cells = {}
        for hours in HOURS:
            research = research_level(NEXUS[hours][i]) * p["research"]["bp_per_level"]
            commander = 500 + 100 * min(NEXUS[hours][i] * 2 // 5, 3)  # the passive in the game today: 5% and 1% at levels 5, 10, 15
            tech = tech_level(hours, day)
            rank = veteran_rank(hours, day)
            in_pool_prompt = pool(research + commander, rules)
            in_pool_tech = pool(research + commander + tech * p["guild_tech"]["bp_per_level"], rules)
            cells[hours] = {"honours_a_day": honours_a_day(hours), "research_node_level": research_level(NEXUS[hours][i]), "tech_level": tech, "veteran_rank": rank,
                            "research_only": FULL + in_pool_prompt, "with_tech": FULL + in_pool_tech,
                            "with_veterans": (FULL + in_pool_prompt) * (FULL + rank * p["veterans"]["bp_per_rank"]) // FULL,
                            "with_both": (FULL + in_pool_tech) * (FULL + rank * p["veterans"]["bp_per_rank"]) // FULL}
        for hours in HOURS:
            for key in ("research_only", "with_tech", "with_veterans", "with_both"):
                cells[hours][key + "_against_4_hours"] = round(cells[hours][key] / cells[4][key], 3)
        out.append({"day": day, "players": cells})
    return out


# --- the fights: does the careful 4-hour player still beat a careless 12-hour one? ---------------

def _army(rules: Rules, army: dict[str, int], level: int, bp: int) -> list[dict[str, Any]]:
    return [rules.unit_stack(u, n, bp, bp, level) for u, n in army.items() if n > 0]


def _raid(rules: Rules, army: dict[str, int], level: int, bp: int, garrison: dict[str, int], their_bp: int) -> dict[str, Any]:
    attackers = _army(rules, army, level, bp)
    defenders = _army(rules, garrison, level, their_bp) + rules.tower_stacks(level, rules.towers_of(level), FULL)
    result = model.resolve(rules.fight, attackers, defenders)
    left = sum(s["left"] * rules.units[s["id"]]["supply"] for s in attackers)
    result["survivors"] = left
    return result


def skill(rules: Rules, bp_4: int, bp_12: int) -> list[dict[str, Any]]:
    """Same Nexus, same march. The 12-hour player's troops are stronger by rank. The careless one sends an even mix
    and keeps an even mix at home; the careful one scouts and sends the best of the armies tried, and garrisons
    the best answer to an even mix."""
    out = []
    for level in (9, 13):
        march = rules.supply_limit(level)
        tried = fights.armies(rules, march, rules.unlocked_units(level), 3)
        even = fights.mixed(rules, level, march)
        home = fights.mixed(rules, level, rules.rival_garrison_supply(level))
        careful_attacks = [_raid(rules, a, level, bp_4, home, bp_12) for a in tried]
        careful_wins = sum(1 for r in careful_attacks if r["won"] and r["survivors"] > 0)
        best_left = max((r["survivors"] for r in careful_attacks if r["won"]), default=0)
        careless = _raid(rules, even, level, bp_12, home, bp_4)
        # Open field, march against march: the careful one answers each army the other could send with the best army tried.
        beaten = {"one_or_two_kinds": [0, 0], "three_or_more_kinds": [0, 0]}
        for foe in tried:
            theirs_of = _army(rules, foe, level, bp_12)
            won = False
            for a in tried:
                ours = _army(rules, a, level, bp_4)
                r = model.resolve(rules.fight, ours, [dict(x) for x in theirs_of])
                if r["won"] and any(x["left"] > 0 for x in ours):
                    won = True
                    break
            key = "one_or_two_kinds" if len(foe) <= 2 else "three_or_more_kinds"
            beaten[key][0] += won
            beaten[key][1] += 1
        mirror_ours, mirror_theirs = _army(rules, even, level, bp_4), _army(rules, even, level, bp_12)
        mirror = model.resolve(rules.fight, mirror_ours, mirror_theirs)
        out.append({"nexus": level, "armies_tried": len(tried),
                    "careful_4h_raids_careless_12h_base": {"armies_that_win": careful_wins, "best_army_supply_left_percent": best_left * 100 // max(march, 1)},
                    "careless_12h_raids_4h_base_with_even_mix": {"won": bool(careless["won"]) and careless["survivors"] > 0, "supply_left_percent": careless["survivors"] * 100 // max(march, 1)},
                    "field_12h_armies_a_scouting_4h_player_can_beat": beaten,
                    "field_same_even_mix_both": "4-hour player wins" if mirror["won"] and any(x["left"] > 0 for x in mirror_ours) else "12-hour player wins"})
    return out


def F_TRIED(row: dict[str, Any]) -> range:
    return range(row["armies_tried"])


def checks(rules: Rules, rows: list[dict[str, Any]], fought: list[dict[str, Any]]) -> list[tuple[bool, str]]:
    p = PROPOSAL
    limit = p["marathon_strength_bp"] / FULL
    worst = max(row["players"][12]["with_both_against_4_hours"] for row in rows)
    top = (FULL + rules.pool(10 ** 6)) * (FULL + p["veterans"]["ranks"] * p["veterans"]["bp_per_rank"]) // FULL
    floor = FULL + rules.pool(research_level(13) * p["research"]["bp_per_level"] + 800)
    gains = [honours_a_day(h + 1) - honours_a_day(h) for h in range(0, 14)]
    careful = all(r["careful_4h_raids_careless_12h_base"]["armies_that_win"] > 0
                  and r["field_12h_armies_a_scouting_4h_player_can_beat"]["one_or_two_kinds"][0] == r["field_12h_armies_a_scouting_4h_player_can_beat"]["one_or_two_kinds"][1]
                  and sum(v[0] for v in r["field_12h_armies_a_scouting_4h_player_can_beat"].values()) * 10 >= len(F_TRIED(r)) * 8 for r in fought)
    mirror = all(r["field_same_even_mix_both"] == "12-hour player wins" for r in fought)
    return [
        (worst <= limit, "12 hours against 4 hours, both lines: %.3f at worst on the days in the table (limit %.2f)" % (worst, limit)),
        (FULL + p["veterans"]["ranks"] * p["veterans"]["bp_per_rank"] <= p["marathon_strength_bp"],
         "Top veteran rank against none: %.2f (limit %.2f), so no two players of one level can be further apart by rank" % (1 + p["veterans"]["ranks"] * p["veterans"]["bp_per_rank"] / FULL, limit)),
        (True, "For the owner: top rank with a full pool against a day-60 player with research only and no rank is %.2f" % (top / floor)),
        (all(a + 1 >= b for a, b in zip(gains, gains[1:])) and gains[-1] > 0, "Each extra hour of a day pays no more than the one before (to within 1, from rounding) and never nothing: %s honours for hours 1 to 14" % gains),
        (careful, "The careful 4-hour player beats the careless 12-hour one: raiding its base, in the field against every army of one or two kinds, and against 8 in 10 of all armies"),
        (mirror, "With the same army on both sides the 12-hour player wins: the hours are worth something"),
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    rules = Rules()
    rows = table(rules)
    at_60 = rows[-1]["players"]
    bp = PROPOSAL["veterans"]["bp_per_rank"]
    fought = skill(rules, FULL + at_60[4]["veteran_rank"] * bp, FULL + at_60[12]["veteran_rank"] * bp)
    passed = checks(rules, rows, fought)
    if args.json:
        print(json.dumps({"proposal": PROPOSAL, "table": rows, "research": research_plan(rules), "skill_day_60": fought,
                          "checks": [{"pass": ok, "what": what} for ok, what in passed]}, indent=1))
        return 0 if all(ok for ok, _ in passed) else 1
    print("Honours a day (10% of attacks lost): " + ", ".join("%d h: %d" % (h, honours_a_day(h)) for h in HOURS))
    print("\nStrength against the 4-hour player of the same day (1.000 = the same)")
    print("%-4s %-6s %-6s %-9s %-6s %-6s | %-9s %-9s %-9s %-9s" % ("day", "hours", "Nexus", "research", "tech", "rank", "research", "+ tech", "+ rank", "+ both"))
    for i, row in enumerate(rows):
        for hours in HOURS:
            c = row["players"][hours]
            print("%-4d %-6d %-6d %-9d %-6d %-6d | %-9.3f %-9.3f %-9.3f %-9.3f" % (row["day"], hours, NEXUS[hours][i], c["research_node_level"], c["tech_level"], c["veteran_rank"],
                  c["research_only_against_4_hours"], c["with_tech_against_4_hours"], c["with_veterans_against_4_hours"], c["with_both_against_4_hours"]))
    print("\nResearch: one queue, all %d nodes to a level" % PROPOSAL["research"]["nodes"])
    for r in research_plan(rules)["levels"]:
        print("  level %d (Lab %2d): %5.1f h each, %7d each = %4.1f hours of production then; all nodes %5.1f days, %5.1f hours of production" % (
            r["node_level"], r["needs_lab"], r["hours_each"], r["cost_each"], r["cost_each_in_hours_of_production_then"], r["all_nodes_days_on_the_queue"], r["all_nodes_hours_of_production"]))
    print("\nDay 60, veteran ranks %d (4 hours) and %d (12 hours)" % (at_60[4]["veteran_rank"], at_60[12]["veteran_rank"]))
    for r in fought:
        print("  Nexus %d: %s" % (r["nexus"], json.dumps({k: v for k, v in r.items() if k != "nexus"})))
    print()
    for ok, what in passed:
        print("%s  %s" % ("PASS" if ok else "FAIL", what))
    return 0 if all(ok for ok, _ in passed) else 1


if __name__ == "__main__":
    sys.exit(main())
