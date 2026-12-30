#!/usr/bin/env bash
# Every check that needs no screen. Usage: ci/test.sh <godot binary>
# Fails on a failed check and on any script or engine error in the output.
# Checks that do not depend on each other run side by side, one per processor.
set -uo pipefail
cd "$(dirname "$0")/.."
godot=$1
jobs=${JOBS:-$(nproc)}
logs=$(mktemp -d)
failed=0
names=()

# Queues a check: start "name" arguments...
start() {
  local n=${#names[@]}
  names+=("$1")
  shift
  while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do wait -n || true; done
  (
    timeout 900 "$godot" --headless "$@" > "$logs/$n.log" 2>&1
    echo $? > "$logs/$n.code"
  ) &
}

# Waits for everything queued, then shows each one's output in order.
finish() {
  wait
  for n in "${!names[@]}"; do
    local code
    code=$(cat "$logs/$n.code" 2> /dev/null || echo "none")
    echo "::group::${names[$n]}"
    cat "$logs/$n.log"
    echo "::endgroup::"
    if [ "$code" != 0 ] || grep -qE 'SCRIPT ERROR|Parse Error|SHADER ERROR|^ERROR:|Failed to load' "$logs/$n.log"; then
      echo "::error::${names[$n]} failed (exit $code)"
      failed=1
    fi
  done
  names=()
  rm -f "$logs"/*
}

scene() {
  local name=$1 file=$2
  shift 2
  start "$name" --fixed-fps 60 --path . "res://tests/$file.tscn" -- "$@"
}

start "Import" --path . --import
finish

start "Every script and shader compiles" --path . -s tests/check_scripts.gd
for car in hoshida-raiko hoshida-kiri-rs stallworth-ironside-454 halden-aster-gt orsini-saetta arcline-vanta; do
  scene "Vehicle physics, $car" physics car=$car
  scene "Turning, $car" handling car=$car
done
scene "Turning at full steering strength" handling car=arcline-vanta steer=1.6
scene "Turning at the least steering strength" handling car=hoshida-raiko steer=0.5
scene "Scoring" scoring
scene "Crash, recover, ghost" recover
scene "Garage to run and back, on every map" flow
# Every map, lane count and traffic level at least once, and the extremes together.
soak() { scene "Traffic: $*" soak "$@"; }
soak minutes=5 seed=11 map=0 lanes=4 traffic=1
soak minutes=5 seed=100 map=0 lanes=4 traffic=2 car=arcline-vanta top=84
soak minutes=4 seed=21 map=0 lanes=2 traffic=3
soak minutes=4 seed=31 map=0 lanes=3 traffic=0
soak minutes=4 seed=41 map=1 lanes=3 traffic=3
soak minutes=4 seed=51 map=1 lanes=2 traffic=1
soak minutes=4 seed=61 map=2 lanes=2 traffic=2
soak minutes=4 seed=71 map=2 lanes=4 traffic=3 car=halden-aster-gt top=72
soak minutes=4 seed=81 map=3 lanes=4 traffic=0 car=arcline-vanta top=95
soak minutes=4 seed=91 map=3 lanes=3 traffic=2
soak minutes=4 seed=3 map=3 lanes=4 traffic=3 clumsy=7
soak minutes=4 seed=1 map=1 lanes=2 traffic=1 clumsy=7
finish

# These two run in real time, so they get the machine to themselves.
start "Touch controls and save file" --path . res://tests/controls.tscn
finish
start "Sound" --path . res://tests/audio.tscn
finish
exit $failed
