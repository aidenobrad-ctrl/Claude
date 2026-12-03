# Performance

**Target:** 60 FPS (16.7 ms per frame) at 1920×1080 on a mid-range PC, for
example a GTX 1660 / RX 6600-class GPU with a 6-core CPU.

Each phase records profiles in `docs/perf/` with the built-in capture tool:

```sh
# CPU cost of game logic + physics (no rendering), deterministic 60 Hz:
godot --headless --path . --fixed-fps 60 -- --autopilot --profile=docs/perf/NAME.json --profile-seconds=20 --quit-after-shot
# Rendered at 1080p (render counters; frame times only on real hardware):
godot --path . --resolution 1920x1080 -- --autopilot --profile=docs/perf/NAME.json --profile-seconds=20 --quit-after-shot
```

`--autopilot` makes the player sprint and jump around the sandbox's waypoint
loop, so every run follows the same route.

## Measurement caveat

The build machine has **no GPU**. Rendered runs use Mesa's *llvmpipe*
software Vulkan driver, which renders a 1080p frame in about 1 s on the CPU.
So:

- **GPU frame time at 1080p has not been measured.** It needs a run on real
  hardware with the second command above. That is the first item to check on
  a real PC.
- Render counters are hardware-independent and valid: draw calls, objects and
  primitives.
- The CPU cost of game logic and physics is measured headless (no rendering)
  as `wall_ms`, the real time per frame.
- Godot's `TIME_PROCESS` / `TIME_PHYSICS_PROCESS` monitors report the worst
  frame of each real second, so they are not meaningful in headless runs that
  are faster than real time. They are kept in the JSON for real-hardware runs.

## Phase 1 results (sandbox, autopilot)

| Metric | avg | p50 | p95 | p99 | max | Source |
| --- | --- | --- | --- | --- | --- | --- |
| CPU per frame, logic + physics (ms) | 0.40 | 0.39 | 0.66 | 0.76 | 1.43 | `phase1_headless_cpu.json` (1200 frames) |
| Draw calls per frame (incl. shadows) | 451 | 455 | 598 | 718 | 724 | `phase1_1080p_lavapipe.json` |
| Primitives (triangles) per frame | 45.1k | 52.2k | 66.4k | 70.4k | 70.8k | `phase1_1080p_lavapipe.json` |
| VRAM used | 277 MB | | | | | `phase1_1080p_lavapipe.json` |

### Reading these numbers

- **CPU.** About 0.4 ms of the 16.7 ms budget goes to the character motor,
  camera, animation trees, Jolt physics for about 660 nodes, and the water
  system. That leaves ample headroom for later phases.
- **GPU load.** 450–720 draw calls and 70k triangles are light for Forward+
  on a mid-range GPU, which can handle several thousand draw calls. No
  bottleneck is expected at this scale, but it still has to be confirmed on
  real hardware.
- **Characters.**

  | Character | Triangles | Surfaces |
  | --- | --- | --- |
  | Nadia | 8.9k | 12 |
  | Cal | 7.1k | 10 |

  One surface is one draw call, plus one per shadow cascade. That is fine for
  two protagonists but not for crowds.

## Known performance work for later phases

1. **Character materials.** Pack each character into one texture atlas and
   one or two surfaces before Phase 4 adds pedestrians. Add LOD meshes and
   visibility ranges for crowds.
2. **Static geometry.** The sandbox is built from many separate boxes. The
   Phase 3 city uses merged meshes per chunk, MultiMesh for repeated props
   (palms, lamps) and HLOD/visibility ranges.
3. **Shadows.** The sun uses Godot's default 4096 px, 4-split directional
   shadow out to 90 m. It is the largest fixed GPU cost. Tune the split
   distances and expose them in the Phase 10 settings menu.
4. **Water.** The water shader reads screen and depth textures. Keep only one
   large water surface visible at a time once the ocean is added in Phase 9.
