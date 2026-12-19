#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="${ROOT}/docs/qa/m4-art"
mkdir -p "${OUT}" "${ROOT}/sim_out"
cd "${ROOT}"

run_view() {
  xvfb-run -a -s "-screen 0 1280x720x24" \
    "${GODOT_BIN}" --path . --rendering-driver opengl3 --audio-driver Dummy \
    "$@"
}

"${GODOT_BIN}" --headless --path . --quit-after 1 --script res://tools/write_fort_log.gd -- --out sim_out/m4_fort.json

run_view res://viewer/barracks_shell.tscn -- --shot menu --out-dir docs/qa/m4-art
mv -f "${OUT}/menu.png" "${OUT}/title.png"

run_view res://viewer/barracks_shell.tscn -- --shot bred --out-dir docs/qa/m4-art
mv -f "${OUT}/bred.png" "${OUT}/barracks.png"

run_view res://viewer/barracks_shell.tscn -- --shot breed --out-dir docs/qa/m4-art

run_view res://viewer/campaign_map.tscn -- --out docs/qa/m4-art/campaign_map.png

run_view res://viewer/battle_viewer.tscn -- \
  --log sim_out/m4_fort.json --shot battle --fort --scenario hold_the_fort \
  --terrain open_field --out docs/qa/m4-art/battle_viewer.png

run_view res://viewer/battle_viewer.tscn -- \
  --log sim_out/m4_fort.json --shot replay --replay --fort --scenario hold_the_fort \
  --terrain open_field --out docs/qa/m4-art/replay.png

echo "M4_SHOTS_OK ${OUT}"
ls -l "${OUT}"
