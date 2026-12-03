# Salt & Neon: design

## Setting

**Palmera** is a fictional Gulf-coast state. Its places and brands are
invented, and nothing is taken from any existing game.

| Region | Role in the game |
| --- | --- |
| **Port Lumen** | A neon beach city with art-deco hotels, a boardwalk, nightclubs, marinas and a downtown with a few high-rises. This is the story hub. |
| **Coral Flats** | Suburbs: cul-de-sacs, strip malls, pools, the fence's pawn shop. |
| **Mangrove Reach** | Swamp: airboat channels, stilt shacks, wildlife, smuggling drops. |
| **Route 9 / the Causeway** | Highways and long bridges between the regions. Used for chases. |
| **The Sable Keys** | An island chain reached by causeway and boat. It has a private-island heist target. |
| **Gulf of Palmera** | Open water for boats, jet skis and the finale. |

## Protagonists

- **Nadia Ferro** grew up in the Sable Keys as a boat mechanic and became a
  getaway driver. She is fast and has the best stamina and swimming.
  Her later perk is driving focus.
- **Cal Okoye** is a former club boxer and a Port Lumen door man. He is
  heavier and slower to turn, and he has the stronger melee.
  His later perk is intimidation.

Both share one movement system. Their differences are data:
`data/movement/*.tres` (speeds, jump, swim, stamina) and
`data/characters/*.tres` (model, height, capsule size).

## Architecture rules

- **Data in Resources.** Tuning lives in `.tres` files, such as
  `MovementProfile`, `CameraProfile` and `CharacterDefinition`, and code reads
  it from there.
- **Controllers write intent; motors act on it.** `PlayerInput`, the autopilot
  and later the AI and partner write `move_input`, `want_sprint` and the jump
  request. `CharacterMotor` turns that intent into movement. Character
  switching in Phase 7 retargets the input; it does not rebuild characters.
- **Visuals are separate from physics.** `CharacterVisual` reads the motor's
  state and drives an AnimationTree, so models can be swapped or reduced in
  detail without touching gameplay.
- **Content is generated.** The characters come from Blender Python scripts,
  and the sandbox level and materials from a Godot tool scene. The scripts are
  committed so any asset can be rebuilt.
- **Every phase ships tests** in `tests/` and a profile in `docs/perf/`.

## Phase plan

| # | Phase | Main deliverables | Status |
| --- | --- | --- | --- |
| 1 | Third-person controller | Walk, run, sprint, stamina, jump, swim, climb-out, steps and slopes, orbit camera, two animated characters, sandbox, tests | **Done** |
| 2 | Driving | Raycast-suspension cars, a motorbike and a boat (buoyancy); enter/exit with animations; damage (deformation, smoke, fire, wrecked state); vehicle camera | Next |
| 3 | World | One detailed Port Lumen city block, then chunk-streamed regions (threaded loading, HLOD/visibility ranges, impostors), road network data | |
| 4 | Pedestrians and traffic | Navigation meshes, a road graph for traffic, lane following, signals, panic/flee/stare reactions | |
| 5 | Combat | Melee (combos, blocks), firearms (hitscan + projectiles), cover system, health and armour, ragdolls (PhysicalBoneSimulator3D) | |
| 6 | Police | 6-star wanted level, line-of-sight witnesses, a search-area circle, escalating response, roadblocks | |
| 7 | Character switching and partner AI | Switch camera transition, the inactive partner follows, fights and drives | |
| 8 | Missions | A 5-mission story arc with a heist; loot sold to a fence; mission scripting as Resources | |
| 9 | Environment | Day/night cycle, weather (rain, storms), ocean waves, wildlife (birds, gators, fish) | |
| 10 | Front end | HUD, minimap, radio stations, phone, social feed, save/load, settings | |

## Phase 1 details

### Movement (`src/characters/character_motor.gd`)

- **Body.** A `CharacterBody3D` with a capsule sized from the definition. The
  body never rotates; `facing_yaw` turns only the visual.
- **Gaits.** Walk, run and sprint, with analog walking on a light stick tilt.
  Turning around uses a separate, faster acceleration.
- **Stamina.** Drains while sprinting or swimming fast. When it runs out, the
  character is exhausted and can't sprint until stamina regenerates past a
  threshold.
- **Jumping.** Jump height is set in metres (v = √(2gh)). A tap gives a short
  hop because of jump-cut gravity, and falls use stronger gravity. Coyote time
  and a jump buffer make jumps forgiving. A hard landing slows the character
  for a moment.
- **Steps and slopes.**
  - Step-up handles obstacles up to `step_height` (stairs, curbs) without
    jumping.
  - Step-down keeps the character grounded on stairs. A capsule touching only
    a step edge doesn't count as being on the floor, so Godot's floor snap
    lets go there.
  - Slopes steeper than `max_slope_degrees` block the character.
- **Water.**
  - `WaterVolume` nodes register with the `WaterSystem` autoload.
  - The character wades in water shallower than `swim_enter_depth`, and swims
    deeper than that, floating on a damped spring.
  - Pressing jump at a low ledge climbs out, after checks for wall height and
    standing room.
- **Platforms.** The character rides moving platforms (`AnimatableBody3D`).

### Camera (`src/camera/third_person_camera.gd`)

- **Updates.** The rig is top-level and updates in `_process` from the
  target's physics-interpolated transform, so it stays smooth at any refresh
  rate.
- **Controls.** Mouse and stick orbit, zoom, and shoulder swap.
- **Collision.** A sphere-cast pulls the camera in instantly when something is
  in the way and eases it back out.
- **Automatic behaviour.** The camera re-centres behind a moving character,
  widens the FOV while sprinting, and never goes below a water surface.

### Animation

- **Clips** (30 fps): idle, walk, run, sprint, jump, fall, land, swim_idle and
  swim. They are authored in `tools/blender/anim_library.py` on a
  humanoid-profile skeleton, so the bone names match Godot's
  `SkeletonProfileHumanoid` for retargeting later.
- **Tree.** `CharacterVisual` builds the AnimationTree in code:
  - a locomotion blend space whose blend points sit at the speeds the clips
    were authored for, with playback scaled outside that range
  - a swim blend space
  - a state transition
  - step smoothing
  - a swim body raise
