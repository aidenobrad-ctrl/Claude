#!/usr/bin/env bash
# Installs an APK on the running emulator, taps DRIVE, steers, and checks that the garage and
# the road are really drawn, that a run starts and the car moves, and that nothing failed.
# Usage: ci/smoke.sh <apk> <folder for screenshots>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
apk=$1
out=$2
app=com.splitsecond.nohesi
patience=${PATIENCE:-150}
mkdir -p "$out"

previews() {
  echo "::group::Pictures"
  for p in "$out"/*.png; do python3 "$here/look.py" --preview "$p"; done
  echo "::endgroup::"
}

fail() {
  echo "::error::$1"
  shot 9-failed
  previews
  adb logcat -d > "$out/logcat.txt"
  grep -E " godot +:|AndroidRuntime|DEBUG  |vulkan|gfxstream" "$out/logcat.txt" | cut -c1-240 | tail -80
  exit 1
}

# Waits for a line the game prints.
await() {
  local end=$((SECONDS + patience))
  until adb logcat -d -s godot | grep -qF "split second: $1"; do
    [ $SECONDS -lt $end ] || fail "never got to: $1"
    sleep 2
  done
  echo "reached: $1"
}

# Android says so when a game has not answered for 5 seconds. An emulator without a graphics
# chip compiles shaders so slowly that it can happen while a run loads, which is reported and
# waved on. Once the car is moving there is no excuse.
frozen() {
  adb shell dumpsys window windows | grep -q "Application Not Responding: $app"
}

answer() {
  if frozen; then
    echo "::warning::Android called the game unresponsive while $1"
    adb logcat -d | grep -E "ANR in|Reason:|Input dispatching timed out" | tail -4
    local x y
    adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
    read -r x y < <(adb shell cat /sdcard/ui.xml | python3 "$here/look.py" --button Wait)
    [ -n "${x:-}" ] && adb shell input tap "$x" "$y"
    sleep 2
    frozen && fail "the game stopped responding while $1"
  fi
  return 0
}

shot() {
  adb exec-out screencap -p > "$out/$1.png"
}

# Takes a screenshot again and again until look.py is happy with it. An emulator has no graphics
# chip, so it can need many seconds for what a phone draws in one frame.
await_picture() {
  local end=$((SECONDS + patience))
  shot "$1"
  until python3 "$here/look.py" "$out/$1.png" ${3:+"$out/$3.png"}; do
    [ $SECONDS -lt $end ] || fail "$2"
    sleep 5
    shot "$1"
  done
}

adb shell am force-stop $app
adb install -r "$apk" || fail "install failed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p $app -c android.intent.category.LAUNCHER 1 > /dev/null
await "garage"
await_picture 1-garage "the garage is not drawn"

# DRIVE sits at the bottom centre of the landscape screen.
read -r w h < <(python3 -c "
import struct, sys
print(*struct.unpack('>II', open(sys.argv[1], 'rb').read(24)[16:24]))" "$out/1-garage.png")
echo "screen ${w}x${h}"
[ "$w" -gt "$h" ] || fail "not in landscape"
adb shell input tap $((w / 2)) $((h * 91 / 100))
await "run"
await "driven 100 m"
answer "loading a run"
await_picture 2-run "the road is not drawn" 1-garage
adb shell input swipe $((h * 32 / 100)) $((h * 85 / 100)) $((h * 32 / 100)) $((h * 85 / 100)) 700
await_picture 3-run "the picture is frozen" 2-run
frozen && fail "the game stopped responding during a run"
adb shell pidof $app > /dev/null || fail "the game closed during a run"
adb logcat -d > "$out/logcat.txt"
grep -E " godot +:" "$out/logcat.txt" | sort | uniq | head -40
if grep -E " godot +: .*ERROR|FATAL EXCEPTION|Fatal signal" "$out/logcat.txt"; then
  fail "errors in the log"
fi
previews
echo "smoke test passed"
