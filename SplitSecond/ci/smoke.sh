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

fail() {
  echo "::error::$1"
  adb logcat -d > "$out/logcat.txt"
  grep -E "godot|AndroidRuntime|DEBUG  |libc    " "$out/logcat.txt" | tail -80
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

shot() {
  adb exec-out screencap -p > "$out/$1.png"
}

adb install -r "$apk" || fail "install failed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p $app -c android.intent.category.LAUNCHER 1 > /dev/null
await "garage"
sleep 15
shot 1-garage
python3 "$here/look.py" "$out/1-garage.png" || fail "the garage is not drawn"

# DRIVE sits at the bottom centre of the landscape screen.
read -r w h < <(python3 -c "
import struct, sys
print(*struct.unpack('>II', open(sys.argv[1], 'rb').read(24)[16:24]))" "$out/1-garage.png")
echo "screen ${w}x${h}"
[ "$w" -gt "$h" ] || fail "not in landscape"
adb shell input tap $((w / 2)) $((h * 91 / 100))
await "run"
await "driven 100 m"
shot 2-run
python3 "$here/look.py" "$out/2-run.png" "$out/1-garage.png" || fail "the road is not drawn"
adb shell input swipe $((h * 32 / 100)) $((h * 85 / 100)) $((h * 32 / 100)) $((h * 85 / 100)) 700
sleep 6
shot 3-run
python3 "$here/look.py" "$out/3-run.png" "$out/2-run.png" || fail "the picture is frozen"
adb shell pidof $app > /dev/null || fail "the game closed during a run"
adb logcat -d > "$out/logcat.txt"
grep -E " godot +:" "$out/logcat.txt" | sort | uniq | head -40
if grep -E "SCRIPT ERROR|SHADER ERROR|FATAL EXCEPTION|Fatal signal" "$out/logcat.txt"; then
  fail "errors in the log"
fi
echo "smoke test passed"
