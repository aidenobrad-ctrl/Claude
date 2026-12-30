#!/usr/bin/env bash
# Installs an APK on the running emulator, starts a run by tapping DRIVE, holds a steering
# button, and checks the game is still alive with no errors in its log.
# Usage: ci/smoke.sh <apk> <folder for screenshots>
set -uo pipefail
apk=$1
out=$2
app=com.splitsecond.nohesi
mkdir -p "$out"
fail() {
  echo "::error::$1"
  adb logcat -d > "$out/logcat.txt"
  grep -E "godot|AndroidRuntime|DEBUG  |libc    " "$out/logcat.txt" | tail -80
  exit 1
}

adb install -r "$apk" || fail "install failed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p $app -c android.intent.category.LAUNCHER 1 > /dev/null
sleep 40
adb shell pidof $app > /dev/null || fail "the game closed while starting"
adb exec-out screencap -p > "$out/1-garage.png"

# DRIVE sits at the bottom centre of the landscape screen.
read -r w h < <(python3 - "$out/1-garage.png" <<'P'
import struct, sys
d = open(sys.argv[1], 'rb').read(24)
print(*struct.unpack('>II', d[16:24]))
P
)
echo "screen ${w}x${h}"
[ "$w" -gt "$h" ] || fail "not in landscape"
adb shell input tap $((w / 2)) $((h * 91 / 100))
sleep 20
adb exec-out screencap -p > "$out/2-run.png"
adb shell input swipe $((h * 32 / 100)) $((h * 85 / 100)) $((h * 32 / 100)) $((h * 85 / 100)) 700
sleep 8
adb exec-out screencap -p > "$out/3-run.png"
adb shell pidof $app > /dev/null || fail "the game closed during a run"
adb logcat -d > "$out/logcat.txt"
grep -iE "godot" "$out/logcat.txt" | head -40
if grep -E "SCRIPT ERROR|SHADER ERROR|FATAL EXCEPTION|Fatal signal" "$out/logcat.txt"; then
  fail "errors in the log"
fi
echo "smoke test passed"
