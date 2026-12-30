# SPLIT SECOND

Night highway traffic cutting for Android, in full 3D. Built with Godot 4.6 (Vulkan Mobile renderer, Jolt physics), arm64 only.

**[Download SplitSecond.apk](https://github.com/aidenobrad-ctrl/Claude/releases/download/splitsecond-latest/SplitSecond.apk)** on your phone, open it, and allow installs from your browser when Android asks. Needs Android 7 or newer.

## Playing

- Pass traffic with less than 1.35 m of air for a **near miss**, less than 0.55 m for a **razor cut**, or cut between two cars at once to **thread the gap**. Each one builds the combo, up to x12, and faster passes are worth more. Touching anything ends the combo.
- Close passes also charge **SPLIT**. Tap it to slow time to about a third. Points count double while it lasts.
- A glancing touch is a scrape. A hard hit is the end of the run. Every run pays credits for the garage.
- The speaker button silences the game at once. The game never takes audio focus, so music from another app keeps playing.

Steering is left/right buttons (slide your thumb across to switch), an analog slider, or tilt. Settings also has auto gas, sensitivity, lane assist, km/h or mph, vibration and graphics.

On a computer: arrows or WASD, Space for the handbrake, Shift for SPLIT, C for the camera, M for sound, Esc to pause.

## How it works

| | |
|---|---|
| `scripts/player_car.gd` | The car. A rigid body on four ray-cast struts at 120 Hz, with springs, dampers, anti-roll bars, a Pacejka-style tyre curve for combined slip, turbo spool, a six-speed gearbox, drag and downforce |
| `scripts/road.gd` | The endless road. A ring of 80 m stretches bent in the vertex shader, with matching physics. The world recentres every 1.5 km |
| `scripts/traffic.gd` | Drivers that follow, brake, signal for at least 1.3 s and change lanes. A look-ahead check stops all four lanes ever being blocked |
| `scripts/run.gd` | Near misses, combo, bullet time and crashes |
| `scripts/sfx.gd` | Every sound, synthesised live on its own thread. There are no recordings |
| `shaders/` | Wet road, street lighting, cars, city and sky. The streetlights and their reflections are calculated, not real lights, which is what makes hundreds of them affordable on a phone |
| `tools/cars/` | The generator that models the cars, run in Blender |

## Checks

`ci/test.sh <godot>` runs everything without a screen: all scripts and shaders compile; each car, stock and fully upgraded, is measured for acceleration, braking, lane changes, drift recovery and barrier hits; simulated touches go through all three steering modes; the synth's levels are checked; and a test driver plays full runs while the traffic is watched for blocked roads and unsignalled moves.

`godot --path . res://tests/shots.tscn -- what=garage,chase,hood out=/tmp` renders screenshots.

## Building

`.github/workflows/splitsecond-apk.yml` runs the checks, builds and signs the APK, plays it on an Android emulator, and publishes it to the `splitsecond-latest` release.

Builds are signed with `ci/splitsecond-ci.jks`, so each installs over the last and keeps the save. That key is public, like the rest of this repository, so it proves nothing about who made an APK. To use a private one, add the secrets `SPLITSECOND_KEYSTORE_BASE64`, `SPLITSECOND_KEYSTORE_PASSWORD` and `SPLITSECOND_KEY_ALIAS`, then uninstall the game once, because Android will not update across different keys.

Font: Barlow Condensed, SIL Open Font License (`assets/fonts/OFL.txt`).
