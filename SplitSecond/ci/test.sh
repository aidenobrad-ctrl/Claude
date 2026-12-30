#!/usr/bin/env bash
# Every check that needs no screen. Usage: ci/test.sh <godot binary>
# Fails on a failed check and on any script or engine error in the output.
set -uo pipefail
cd "$(dirname "$0")/.."
godot=$1
log=$(mktemp)
failed=0

run() {
  local name=$1
  shift
  echo "::group::$name"
  "$godot" --headless "$@" 2>&1 | tee "$log"
  local code=${PIPESTATUS[0]}
  echo "::endgroup::"
  if [ "$code" -ne 0 ] || grep -qE 'SCRIPT ERROR|Parse Error|SHADER ERROR|^ERROR:|Failed to load' "$log"; then
    echo "::error::$name failed (exit $code)"
    failed=1
  fi
}

run "Import" --path . --import
run "Every script and shader compiles" --path . -s tests/check_scripts.gd
run "Vehicle physics" --fixed-fps 60 --path . res://tests/physics.tscn
run "Touch controls and save file" --path . res://tests/controls.tscn
run "Scoring" --fixed-fps 60 --path . res://tests/scoring.tscn
run "Garage to run to wreck and back" --fixed-fps 60 --path . res://tests/flow.tscn
run "Sound" --path . res://tests/audio.tscn
run "Traffic, starter car" --fixed-fps 60 --path . res://tests/soak.tscn -- minutes=5 seed=11
run "Traffic, flat out" --fixed-fps 60 --path . res://tests/soak.tscn -- minutes=5 seed=100 car=arcline-vanta top=84
exit $failed
