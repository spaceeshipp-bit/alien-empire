#!/usr/bin/env python3
"""The real game, several seeds at once: what a player loses asleep and awake, and how often a fight can go wrong.

Runs the rules' own pace player (tools/empire_pace.gd) once per seed in separate processes, and reads every battle
report it files. Nothing here is a model: each number comes from client/empire/ running headless.

    python3 tools/empire_balance_pace.py --hours 4 --days 10 --seeds 3 [--jobs 3] [--json]

A night is the time between the evening sitting's end and the morning's start. Losses are in hours of the base's
own production at the time, so they compare across levels.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import shutil
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parents[1]
DAY, HOUR = 86400, 3600
NIGHT_LIMIT_HOURS = 8  # proposed, provisional: the most a night may cost, in hours of production (docs/BALANCE.md)

WRAPPER = '''extends "%s"
## Written by tools/empire_balance_pace.py: one seed of the pace player, with every battle report kept.
var _seen: Dictionary = {}
var _log: Array = []
var _changes: Array = []  # ["a.b", value]: balance numbers to try, set on the running game and never written to the config
var _changed: bool = false


func _init() -> void:
	var args: Dictionary = {"seed": 1, "days": 3, "hours": 4}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		if parts.size() == 2 and args.has(parts[0]):
			args[parts[0]] = int(parts[1])
		elif parts.size() == 3 and parts[0] == "set":
			_changes.append([parts[1], int(parts[2])])
	_play(args["seed"], args["days"], int(args["hours"]) * HOUR)
	var totals: Dictionary = _e.save()["totals"]
	_log.append({"summary": true, "sped_s": int(totals.get("speedup_build_s", 0)), "build_s": int(totals.get("speedup_build_s", 0)) + int(totals.get("built_s", 0)),
		"won_s": int(totals.get("speedup_won_s", 0))})
	var did: Array = []
	for row: Array in _done:
		if row[1] != "collect" and (int(row[0]) / DAY + 1) in [1, 7, 14, 30, 60]:
			did.append(row)
	_log.append({"choices": true, "did": did})
	print("BALANCE " + JSON.stringify(_log))
	quit()


func _visit(t: int) -> void:
	if not _changed:
		_changed = true
		for change: Array in _changes:
			var at: Variant = _e._c
			var keys: PackedStringArray = String(change[0]).split(".")
			for i in keys.size() - 1:
				at = at[keys[i]]
			assert(at.has(keys[-1]), "no such balance number: " + String(change[0]))
			at[keys[-1]] = change[1]
	super(t)
	var made: int = 0
	var res: Dictionary = _e.resources()
	for id: String in ["alloy", "energy"]:
		made += int(res[id]["per_hour"])
	for report: Dictionary in _e.reports():
		if report["kind"] != "battle" or _seen.has(report["id"]):
			continue
		_seen[report["id"]] = true
		var loot: int = 0
		for id: String in ["alloy", "energy"]:
			loot += int(report["loot"].get(id, 0))
		var lost: int = 0
		var sent: int = 0
		for unit: String in report["sides"]["you"]:
			if _e._units.has(unit):
				var one: Dictionary = _e._unit_cost(unit, _e.nexus())
				var row: Dictionary = report["sides"]["you"][unit]
				lost += (int(row["lost"]) - int(row["wounded"])) * (int(one.get("alloy", 0)) + int(one.get("energy", 0)))
				sent += int(row["sent"])
		_log.append({"at": int(report["at"]) - START, "seen": t, "attacking": report["attacking"], "kind": report["site_kind"], "won": report["won"], "loot": loot,
			"dead_cost": lost, "sent": sent, "made": made, "nexus": _e.nexus(), "upgrades": _built.size(), "strength": report["strength"], "invasion": report.get("invasion", false)})
'''


def run_seed(godot: str, wrapper: Path, seed: int, days: int, hours: int, timeout: int, changes: list[str]) -> dict[str, Any]:
    done = subprocess.run([godot, "--headless", "--path", str(REPO / "client"), "-s", str(wrapper), "--", "seeds=0", f"seed={seed}", f"days={days}", f"hours={hours}", *("set=" + change for change in changes)],
                          capture_output=True, timeout=timeout, check=False)
    text = done.stdout.decode("utf-8", "replace")
    lines = [line for line in text.splitlines() if line.startswith("BALANCE ")]
    if not lines:
        raise RuntimeError(f"seed {seed}: the game printed no result\n{text[-800:]}\n{done.stderr.decode('utf-8', 'replace')[-800:]}")
    return {"seed": seed, "battles": json.loads(lines[0][8:]), "days": [line for line in text.splitlines() if line.startswith("day ")]}


def asleep(at: int, hours: int) -> bool:
    day, second = divmod(at, DAY)
    active = hours * HOUR
    if day == 0:
        return second >= active
    return not (second < active // 2 or 11 * HOUR <= second < 11 * HOUR + active - active // 2)


def by_hour(did: list[list[Any]], hours: int) -> dict[int, list[dict[str, Any]]]:
    """For days 1, 7, 14, 30 and 60: each hour of play in order, with the choices made in it (collecting isn't one), how many
    kinds of choice, the share the commonest kind took, and the longest wait between two."""
    out: dict[int, list[dict[str, Any]]] = {}
    active = hours * HOUR
    for day in sorted({int(t) // DAY for t, _ in did}):
        starts = [(day * DAY, active)] if day == 0 else [(day * DAY, active // 2), (day * DAY + 11 * HOUR, active - active // 2)]
        rows = []
        for start, length in starts:
            for hour in range(0, length, HOUR):
                mine = sorted((int(t), what) for t, what in did if start + hour <= int(t) < start + min(hour + HOUR, length))
                kinds: dict[str, int] = {}
                for _, what in mine:
                    kinds[what] = kinds.get(what, 0) + 1
                edges = [start + hour] + [t for t, _ in mine] + [start + min(hour + HOUR, length)]
                span = min(HOUR, length - hour)
                rows.append({"hour": len(rows) + 1, "choices_per_10_minutes": round(len(mine) * 600 / span, 1), "kinds": len(kinds),
                             "commonest": max(kinds, key=lambda k: kinds[k]) if kinds else "", "commonest_share": round(max(kinds.values()) / len(mine), 2) if mine else 0,
                             "longest_wait_minutes": round(max(b - a for a, b in zip(edges, edges[1:])) / 60, 1)})
        out[day + 1] = rows
    return out


def measure(run: dict[str, Any], days: int, hours: int) -> dict[str, Any]:
    summary = next((b for b in run["battles"] if b.get("summary")), {"sped_s": 0, "build_s": 1})
    did = next((b["did"] for b in run["battles"] if b.get("choices")), [])
    battles = [b for b in run["battles"] if not b.get("summary") and not b.get("choices")]
    ours = [b for b in battles if b["attacking"]]
    swarms = [b for b in battles if b.get("invasion")]
    battles = [b for b in battles if not b.get("invasion")]
    home = [b for b in battles if not b["attacking"] and b["kind"] == "home"]
    ground = [b for b in battles if not b["attacking"] and b["kind"] != "home"]
    # Two rivals may come together, the second within a minute of the first: that is one raid, lost if either fight is.
    joined: list[dict[str, Any]] = []
    for b in sorted(home, key=lambda b: b["at"]):
        if joined and b["at"] - joined[-1]["last"] <= 60:
            last = joined[-1]
            last.update({"last": b["at"], "won": last["won"] and b["won"], "loot": last["loot"] + b["loot"], "dead_cost": last["dead_cost"] + b["dead_cost"], "parts": last["parts"] + 1})
        else:
            joined.append(dict(b, last=b["at"], parts=1))
    home = joined
    # A night runs from the evening sitting's end to the next morning: charge each loss at home to the night (or day gap) it fell in.
    nights: dict[int, float] = {}
    for b in home + ground:
        if asleep(b["at"], hours):
            night = (b["at"] - 11 * HOUR) // DAY
            nights[night] = nights.get(night, 0) + (b["loot"] + b["dead_cost"]) / max(b["made"], 1)
    worst = max(nights.values(), default=0.0)
    close = [b for b in ours if b["strength"]["them"] * 100 >= b["strength"]["you"] * 70]
    return {"seed": run["seed"], "nexus": battles[-1]["nexus"] if battles else 1, "upgrades": battles[-1]["upgrades"] if battles else 0,
            "nexus_by_day": {day: max((b["nexus"] for b in battles if b["at"] < day * DAY), default=1) for day in (7, 14, 21, 30, 45, 60) if day <= days},
            "our_attacks": len(ours), "our_attacks_lost": sum(1 for b in ours if not b["won"]), "our_attacks_against_70_percent_or_more_of_our_strength": len(close),
            "raids_on_home": len(home), "raids_on_home_fell": sum(1 for b in home if not b["won"]),
            "raids_on_home_asleep": sum(1 for b in home if asleep(b["at"], hours)), "raids_on_home_asleep_fell": sum(1 for b in home if asleep(b["at"], hours) and not b["won"]),
            "raiders_strength_percent_of_ours_median": round(statistics.median([b["strength"]["them"] * 100 / max(b["strength"]["you"], 1) for b in home]), 0) if home else None,
            "raid_days": len({b["at"] // DAY for b in home}), "joint_raids": sum(1 for b in home if b["parts"] > 1), "speed_ups_share_of_build_time": round(summary["sped_s"] / max(summary["build_s"], 1), 2), "speed_ups_won_hours": round(summary.get("won_s", 0) / HOUR, 1), "invasions": len(swarms), "invasions_lost": sum(1 for b in swarms if not b["won"]),
            "invasions_loot_hours_of_production": round(sum(b["loot"] / max(b["made"], 1) for b in swarms if b["won"]), 1),
            "our_attacks_loot_hours_of_production": round(sum(b["loot"] / max(b["made"], 1) for b in ours), 1),
            "our_attacks_dead_hours_of_production": round(sum(b["dead_cost"] / max(b["made"], 1) for b in ours), 1),
            "rival_raids": sum(1 for b in ours if b["kind"] == "rival"), "rival_raids_lost": sum(1 for b in ours if b["kind"] == "rival" and not b["won"]),
            "rival_raids_loot_over_dead": round(sum(b["loot"] for b in ours if b["kind"] == "rival") / max(sum(b["dead_cost"] for b in ours if b["kind"] == "rival"), 1), 1),
            "fights_for_our_ground": len(ground), "fights_for_our_ground_lost": sum(1 for b in ground if not b["won"]),
            "threats_per_active_hour": round((len(home) + len(ground)) / max(days * hours, 1), 2),
            "threats_that_succeeded_per_day": round(sum(1 for b in home + ground if not b["won"]) / days, 2),
            "nights_with_a_loss": len([v for v in nights.values() if v > 0]), "worst_night_hours_of_production": round(worst, 1),
            "all_nights_hours_of_production": round(sum(nights.values()), 1), "last_day": run["days"][-1][:160] if run["days"] else "", "by_hour": by_hour(did, hours)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--hours", type=int, default=4)
    parser.add_argument("--days", type=int, default=10)
    parser.add_argument("--seeds", type=int, default=3)
    parser.add_argument("--jobs", type=int, default=3, help="processes at once; the machine is shared, so 3 at most")
    parser.add_argument("--timeout", type=int, default=900)
    parser.add_argument("--godot", default=shutil.which("godot") or "godot")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--set", action="append", default=[], help="a.b=whole number: try a balance number without editing the config")
    parser.add_argument("--raw", help="also write every battle of every seed to this file")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        wrapper = Path(folder) / "empire_balance_pace_run.gd"
        wrapper.write_text(WRAPPER % (REPO / "tools" / "empire_pace.gd").as_posix(), encoding="utf-8")
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(args.jobs, 3)) as pool:
            runs = list(pool.map(lambda seed: run_seed(args.godot, wrapper, seed, args.days, args.hours, args.timeout, args.set), range(1, args.seeds + 1)))
    if args.raw:
        Path(args.raw).write_text(json.dumps(runs), encoding="utf-8")
    rows = [measure(run, args.days, args.hours) for run in runs]
    worst = max(row["worst_night_hours_of_production"] for row in rows)
    out = {"hours": args.hours, "days": args.days, "seeds": rows, "worst_night_hours_of_production": worst, "night_limit_hours_of_production": NIGHT_LIMIT_HOURS,
           "night_within_limit": worst <= NIGHT_LIMIT_HOURS,
           "median": {key: statistics.median(row[key] for row in rows) for key in rows[0] if all(isinstance(row[key], (int, float)) for row in rows) and key != "seed"}}
    if args.json:
        print(json.dumps(out, indent=1))
    else:
        for row in rows:
            print(json.dumps({key: value for key, value in row.items() if key != "by_hour"}))
            for day, hours_of_day in row["by_hour"].items():
                print("  seed %d day %d, per hour of play: choices per 10 minutes %s; kinds %s; commonest share %s; longest wait (min) %s" % (
                    row["seed"], day, [h["choices_per_10_minutes"] for h in hours_of_day], [h["kinds"] for h in hours_of_day],
                    [h["commonest_share"] for h in hours_of_day], [h["longest_wait_minutes"] for h in hours_of_day]))
        print("median over %d seeds: %s" % (len(rows), json.dumps(out["median"])))
        print("%s  A night asleep: worst %.1f hours of production lost (proposed limit %d)" % ("PASS" if out["night_within_limit"] else "FAIL", worst, NIGHT_LIMIT_HOURS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
