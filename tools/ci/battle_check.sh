#!/usr/bin/env bash
# Plays every stage through the battle screen with the autoplay builder
# (client/scenes/battle.gd), replays each spec and command log on the headless
# worker, and fails unless both reach the same final hash (M1: the client's
# battle is the battle the server would verify) and the builder clears the
# stage. Then the same for a raid on every base, and for a battle and a raid
# played by touch. With --video, also records 40 seconds of the first stage played with
# Godot's Movie Maker to build/battle-check/battle.mp4.
#
#   tools/ci/battle_check.sh [--video] [stage id ...]    (default: every stage)
# Needs godot on PATH, the sim library synced into both projects, both
# projects imported, and xvfb-run for the desktop renderer.
set -euo pipefail

video=""
stages=()
for arg in "$@"; do
  if [ "$arg" = "--video" ]; then video=1; else stages+=("$arg"); fi
done
root="$(pwd)"
if [ "${#stages[@]}" -eq 0 ]; then
  ids="$(python3 -c 'import json; print("\n".join(s["id"] for s in json.load(open("client/data/config_bundle.json"))["data"]["stages"]["stages"]))')"
  mapfile -t stages <<< "$ids"
fi

# Replays a battle the client played on the worker, and compares the final hashes.
#   replay <folder with client.json> <stage id>
replay() {
  python3 - "$1" "$2" <<'PY'
import json, sys
out, stage = sys.argv[1:]
doc = json.load(open(f"{out}/client.json"))
json.dump(doc["spec"], open(f"{out}/spec.json", "w"))
result = doc["result"]
print(f"client {stage}: {result['outcome']} at tick {result['ticks']}, "
      f"{len(doc['spec']['commands'])} commands, hash {result['final_hash']}")
if doc["spec"]["battle_id"] != stage:
    sys.exit(f"error: asked for {stage}, but the client played {doc['spec']['battle_id']}")
PY
  tools/ci/run_godot.sh 120 godot --headless --path worker --script res://cli/replay.gd -- \
    --bundle "$root/client/data/config_bundle.json" --battle "$root/$1/spec.json" > "$1/worker.json"
  python3 - "$1" "$2" <<'PY'
import json, sys
out, stage = sys.argv[1:]
client = json.load(open(f"{out}/client.json"))["result"]
text = open(f"{out}/worker.json").read()
worker = json.loads(text[text.index("{"):])
print(f"worker {stage}: {worker['outcome']} at tick {worker['ticks']}, hash {worker['final_hash']}")
if worker["final_hash"] != client["final_hash"]:
    sys.exit("error: the worker's replay doesn't match the battle the client played")
PY
}

# A script that plays by touch, as a player who has never played: no saves, no hints seen.
# A script error only stops the function it's in, so one in the output fails the run even
# if the script says it passed.
#   touch_run <seconds> <script in tools/ci> <args...>
touch_run() {
  local limit="$1" script="$2" user log status=0
  shift 2
  user="$(mktemp -d)"
  log="build/battle-check/$script/run.log"
  XDG_DATA_HOME="$user" tools/ci/run_godot.sh "$limit" xvfb-run -a -s "-screen 0 1280x1600x24" \
    godot --path client --rendering-driver opengl3 --script "$root/tools/ci/$script.gd" -- "$@" 2>&1 | tee "$log" || status=$?
  if grep -q "SCRIPT ERROR" "$log"; then
    echo "error: $script.gd hit a script error, so checks were skipped" >&2
    return 1
  fi
  return "$status"
}

for stage in "${stages[@]}"; do
  out="build/battle-check/$stage"
  mkdir -p "$out"
  rm -f "${out:?}/client.json" "${out:?}/worker.json"  # an earlier run's files must not stand in for this one's
  tools/ci/run_godot.sh 300 xvfb-run -a godot --path client --rendering-driver opengl3 res://scenes/battle.tscn \
    -- --stage "$stage" --autoplay --fast --quit-at-end --replay-out "$root/$out/client.json"
  replay "$out" "$stage"
  python3 -c 'import json, sys
sys.exit(0 if json.load(open(sys.argv[1]))["result"]["outcome"] == "cleared" else "error: the autoplay builder should clear this stage")' "$out/client.json"
done

# Every base, attacked by auto-deploy with its own plan, through the raid screen (D-045).
raids="$(python3 -c 'import json; print("\n".join(b["id"] for b in json.load(open("client/data/config_bundle.json"))["data"]["raids"]["bases"]))')"
for base in $raids; do
  out="build/battle-check/$base"
  mkdir -p "$out"
  rm -f "${out:?}/client.json" "${out:?}/worker.json"
  tools/ci/run_godot.sh 300 xvfb-run -a godot --path client --rendering-driver opengl3 res://scenes/raid.tscn \
    -- --raid "$base" --autoplay --fast --quit-at-end --replay-out "$root/$out/client.json"
  replay "$out" "$base"
  python3 -c 'import json, sys
sys.exit(0 if json.load(open(sys.argv[1]))["result"]["outcome"] == "breached" else "error: the attack plan should breach this base")' "$out/client.json"
done

# A battle and a raid played by touch, as a player who has never played:
# building or deploying, info panels, hints, speed and pause.
for play in tap_battle:landfall_03 tap_raid:twin_forks; do
  script="${play%%:*}"
  out="build/battle-check/$script"
  mkdir -p "$out"
  rm -f "${out:?}/client.json" "${out:?}/worker.json"
  touch_run 300 "$script" --replay-out "$root/$out/client.json" --shots "$root/$out"
  replay "$out" "${play##*:}"
done

# The empire game played by touch, as a new player: base, map, attack, report, Rift, alarm.
out="build/battle-check/tap_empire"
mkdir -p "$out"
rm -f "${out:?}/client.json" "${out:?}/worker.json"
touch_run 900 tap_empire --replay-out "$root/$out/client.json" --shots "$root/$out"
# Its last Rift battle: the level's difficulty, the commander's bonus and their ability replay too.
replay "$out" landfall_03
python3 -c 'import json, sys
spec = json.load(open(sys.argv[1]))["spec"]
used = [c for c in spec["commands"] if c["type"] == "ability"]
sys.exit(0 if spec["rift"]["difficulty_bp"] > 10000 and used else "error: the Rift battle should have its difficulty and an ability used")' "$out/client.json"

# Every order of the map by touch: scout, attack, gather, reinforce, camp, hold and recall.
mkdir -p build/battle-check/tap_map
touch_run 400 tap_map --shots "$root/build/battle-check/tap_map"
echo "RESULT: PASS (${#stages[@]} stage(s), every base, and a battle and a raid played by touch: each replays to the same hash; and the empire game played by touch)"

if [ -n "$video" ]; then
  out="build/battle-check"
  xvfb-run -a -s "-screen 0 1280x1600x24" godot --path client --rendering-driver opengl3 \
    --write-movie "$root/$out/battle.avi" --fixed-fps 30 --quit-after 1200 res://scenes/battle.tscn \
    -- --stage "${stages[0]}" --autoplay
  ffmpeg -loglevel error -y -i "$out/battle.avi" -c:v libx264 -pix_fmt yuv420p -crf 26 -movflags +faststart "$out/battle.mp4"
  rm -f "${out:?}/battle.avi"
  echo "video: $out/battle.mp4 ($(du -h "$out/battle.mp4" | cut -f1))"
fi
