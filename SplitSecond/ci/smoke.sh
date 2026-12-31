#!/usr/bin/env bash
# Installs an APK on the running emulator, types a cheat code, taps DRIVE, steers, and checks
# that the code works on Android's own keyboard, that the garage and the road are really drawn,
# that a run starts and the car moves, and that nothing failed.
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
  grep -E " godot +:|AndroidRuntime|DEBUG  |vulkan|gfxstream|lowmemorykiller|Activity.*(Killing|died|crash|START u0)|ANR in|$app.*(died|kill)" "$out/logcat.txt" | cut -c1-240 | tail -80
  exit 1
}

# What is on the screen, by package name.
front() {
  adb shell dumpsys activity activities | grep -m1 -oE "(topResumedActivity|mResumedActivity|ResumedActivity)[=:].*" | grep -oE "[a-z][A-Za-z0-9_.]+/" | head -1 | tr -d /
}

launch() {
  adb shell monkey -p $app -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
}

# Waits for a line the game prints.
await() {
  local end=$((SECONDS + patience)) covered=0 top
  until adb logcat -d -s godot | grep -qF "split second: $1"; do
    [ $SECONDS -lt $end ] || fail "never got to: $1"
    adb shell pidof $app > /dev/null || fail "the game closed before: $1"
    # A phone that is still starting up can put its home screen over the game, which pauses it.
    top=$(front)
    if [ -n "$top" ] && [ "$top" != "$app" ]; then
      covered=$((covered + 1))
      [ $covered -le 3 ] || fail "something keeps covering the game: $top"
      echo "::warning::$top came up over the game, bringing it back"
      launch
      sleep 3
    fi
    answer "loading"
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
    answer "drawing its first pictures"
    sleep 5
    shot "$1"
  done
}

adb shell am force-stop $app
adb install -r "$apk" || fail "install failed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
# Give the phone time to reach its own home screen first.
for _ in $(seq 30); do
  case "$(front)" in *launcher*) break ;; esac
  sleep 2
done
echo "in front before starting: $(front)"
adb logcat -c
launch
sleep 3
await "garage"
await_picture 1-garage "the garage is not drawn"
answer "opening the garage"

read -r w h < <(python3 -c "
import struct, sys
print(*struct.unpack('>II', open(sys.argv[1], 'rb').read(24)[16:24]))" "$out/1-garage.png")
echo "screen ${w}x${h}"
[ "$w" -gt "$h" ] || fail "not in landscape"

# Settings, ENTER A CODE, type one, and DONE twice. Places are in the interface's own units,
# where the screen is 720 high.
adb shell input tap $((w - 89 * h / 720)) $((43 * h / 720))
sleep 5
adb shell input tap $((w / 2 + 333 * h / 720)) $((537 * h / 720))
await "cheat codes"
for _ in $(seq 20); do
  adb shell dumpsys input_method | grep -q "mInputShown=true" && break
  sleep 2
done
sleep 3
shot 1-keyboard
adb shell dumpsys input_method | grep -q "mInputShown=true" || fail "the phone's keyboard does not come up"
echo "the phone's keyboard is up"
adb shell input text wow3456
sleep 2
shot 1-typed
adb shell input tap $((w / 2 + 276 * h / 720)) $((129 * h / 720))
await "code worked, +20000"
sleep 2
adb shell input tap $((w / 2 + 276 * h / 720)) $((55 * h / 720))
sleep 3
adb shell input tap $((w / 2 + 387 * h / 720)) $((116 * h / 720))
sleep 3
answer "typing a cheat code"

# DRIVE sits at the bottom centre of the landscape screen.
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
