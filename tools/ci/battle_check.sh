#!/usr/bin/env bash
# Plays every stage through the battle screen with the autoplay builder
# (client/scenes/battle.gd), replays each spec and command log on the headless
# worker, and fails unless both reach the same final hash (M1: the client's
# battle is the battle the server would verify) and the builder clears the
# stage. Then plays one by touch, with retargets in its log. With --video, also records 40 seconds of the first stage played with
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
print(f"client {stage}: {result['outcome']} at tick {result['ticks']}, {result['lives']} lives, "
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

for stage in "${stages[@]}"; do
  out="build/battle-check/$stage"
  mkdir -p "$out"
  rm -f "$out"/*.json  # an earlier run's files must not stand in for this one's
  tools/ci/run_godot.sh 300 xvfb-run -a godot --path client --rendering-driver opengl3 res://scenes/battle.tscn \
    -- --stage "$stage" --autoplay --fast --quit-at-end --replay-out "$root/$out/client.json"
  replay "$out" "$stage"
  python3 -c 'import json, sys
sys.exit(0 if json.load(open(sys.argv[1]))["result"]["outcome"] == "cleared" else "error: the autoplay builder should clear this stage")' "$out/client.json"
done

# A battle played by touch: building, info panels, hints, retargeting, speed and
# pause (tools/ci/tap_battle.gd), as a player who has never played.
out="build/battle-check/taps"
rm -rf "$out"
mkdir -p "$out/user"
XDG_DATA_HOME="$root/$out/user" tools/ci/run_godot.sh 200 xvfb-run -a -s "-screen 0 1280x1600x24" \
  godot --path client --rendering-driver opengl3 --script "$root/tools/ci/tap_battle.gd" \
  -- --replay-out "$root/$out/client.json" --shots "$root/$out"
replay "$out" landfall_03
echo "RESULT: PASS (${#stages[@]} stage(s) and a battle played by touch: each replays to the same hash)"

if [ -n "$video" ]; then
  out="build/battle-check"
  xvfb-run -a -s "-screen 0 1280x1600x24" godot --path client --rendering-driver opengl3 \
    --write-movie "$root/$out/battle.avi" --fixed-fps 30 --quit-after 1200 res://scenes/battle.tscn \
    -- --stage "${stages[0]}" --autoplay
  ffmpeg -loglevel error -y -i "$out/battle.avi" -c:v libx264 -pix_fmt yuv420p -crf 26 -movflags +faststart "$out/battle.mp4"
  rm -f "$out/battle.avi"
  echo "video: $out/battle.mp4 ($(du -h "$out/battle.mp4" | cut -f1))"
fi
