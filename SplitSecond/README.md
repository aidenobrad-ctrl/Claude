# SPLIT SECOND

Night highway traffic cutting for Android, in full 3D. Built with Godot 4.6 (Vulkan Mobile renderer, Jolt physics), arm64 only.

**[Download SplitSecond.apk](https://github.com/aidenobrad-ctrl/Claude/releases/download/splitsecond-latest/SplitSecond.apk)** on your phone, open it, and allow installs from your browser when Android asks. Needs Android 7 or newer.

## Playing

- Every car you pass scores, and the tighter the pass the more it is worth. **Points × speed × combo**: speed is your km/h over 100, and close passes (under 1.35 m of air) build the combo up to x10. Your score is at the top in the middle.
- Close passes also charge **SPLIT**. Tap it to slow time to about a third. Points count double while it lasts.
- **There is no wreck.** Touching anything only ends the combo. After a hard hit, steer into the slide and catch it, and you keep your score. If you are still facing the wrong way, upside down or stuck after 5 seconds, the score is banked and you are put back on the road as a **ghost**: for 5 seconds traffic passes straight through you, then you are solid and it is on again.
- Traffic keeps to its lanes. Nobody ever changes lane, and there is always a way through.
- **Choose road** in the garage: four places (Midnight Loop, Skyline Bridge, Canyon Pass, Harbor Tunnel), 2, 3 or 4 lanes, and light, normal, heavy or rush hour traffic. Fewer lanes pay more.
- Every run pays credits for new cars and upgrades. End a run from the pause menu.
- The speaker button silences the game at once. The game never takes audio focus, so music from another app keeps playing.

Steering is left/right buttons (slide your thumb across to switch), an analog slider, or tilt. Settings also has steering strength, a screen shake slider (down to off), auto gas, lane assist, which settles the car in its lane and softens running into a barrier, km/h or mph, vibration, graphics and a box for cheat codes.

On a computer: arrows or WASD, Space for the handbrake, Shift for SPLIT, C for the camera, M for sound, Esc to pause.

## How it works

| | |
|---|---|
| `scripts/player_car.gd` | The car. A rigid body on four ray-cast struts at 120 Hz, with springs, dampers, anti-roll bars, a Pacejka-style tyre curve for combined slip, turbo spool, a six-speed gearbox, drag and downforce |
| `scripts/places.gd` | The four maps: how much each one bends and climbs, its lighting, fog and what a lane count pays |
| `scripts/road.gd` | The endless road. A ring of 80 m stretches bent in the vertex shader, with matching physics. The world recentres every 1.5 km |
| `scripts/traffic.gd` | Drivers that each keep to one lane, follow and brake. Anyone about to close the last open lane hangs back instead |
| `scripts/run.gd` | Scoring, combo, bullet time, recovering from a crash and the ghost restart |
| `scripts/warmup.gd` | Compiles the shaders a piece at a time behind LOADING, so the first run after an install does not freeze |
| `scripts/sfx.gd` | Every sound, synthesised live on its own thread. There are no recordings |
| `shaders/` | Wet road, street lighting, cars, city, hills, water and sky. The streetlights and their reflections are calculated, not real lights, which is what makes hundreds of them affordable on a phone |
| `tools/cars/` | The generator that models the cars, run in Blender |

## Checks

`ci/test.sh <godot>` runs everything without a screen: all scripts and shaders compile; each car, stock and fully upgraded, is measured for turn-in, cornering, acceleration, braking, drift recovery and barrier hits; 48 staged crashes check that a slide can be caught and that the ghost restart works; simulated touches go through all three steering modes; the synth's levels are checked; and a test driver plays full runs on every map, lane count and traffic level while the traffic is watched for blocked roads and anyone leaving their lane.

`godot --path . res://tests/shots.tscn -- what=garage,chase,hood map=1 lanes=3 traffic=2 out=/tmp` renders screenshots.

## Building

`.github/workflows/splitsecond-apk.yml` runs the checks, builds and signs the APK, plays it on an Android emulator, and publishes it to the `splitsecond-latest` release.

Builds are signed with `ci/splitsecond-ci.jks`, so each installs over the last and keeps the save. That key is public, like the rest of this repository, so it proves nothing about who made an APK. To use a private one, add the secrets `SPLITSECOND_KEYSTORE_BASE64`, `SPLITSECOND_KEYSTORE_PASSWORD` and `SPLITSECOND_KEY_ALIAS`, then uninstall the game once, because Android will not update across different keys.

Font: Barlow Condensed, SIL Open Font License (`assets/fonts/OFL.txt`).
