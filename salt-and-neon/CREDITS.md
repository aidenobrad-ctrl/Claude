# Credits and licenses

Every third-party file in this project is listed here with its source, author
and license. Each license was checked on the source's own site before the
file was added. Anything not listed was made for this project.

## Third-party assets

### Ground textures — ambientCG (CC0 1.0)

All ambientCG assets are released under the Creative Commons CC0 1.0
Universal Public Domain Dedication (<https://ambientcg.com/license>, verified).
The 1K JPG versions were used: colour, OpenGL normal and roughness maps.
Attribution is not required but is given here anyway.

| File(s) in `assets/textures/ground/` | ambientCG asset | Author | Used for |
| --- | --- | --- | --- |
| `sand_Ground080_*` | [Ground080](https://ambientcg.com/view?id=Ground080) | Lennart Demes (ambientCG) | Beach sand |
| `grass_Grass004_*` | [Grass004](https://ambientcg.com/view?id=Grass004) | Lennart Demes (ambientCG) | Lawns |
| `asphalt_Asphalt026C_*` | [Asphalt026C](https://ambientcg.com/view?id=Asphalt026C) | Lennart Demes (ambientCG) | Roads |
| `pavers_PavingStones130_*` | [PavingStones130](https://ambientcg.com/view?id=PavingStones130) | Lennart Demes (ambientCG) | Promenade / deck |
| `concrete_Concrete034_*` | [Concrete034](https://ambientcg.com/view?id=Concrete034) | Lennart Demes (ambientCG) | Walls, stairs, ramps |
| `pool_tiles_Tiles107_*` | [Tiles107](https://ambientcg.com/view?id=Tiles107) | Lennart Demes (ambientCG) | Pool lining |

### Sky — Poly Haven (CC0 1.0)

All Poly Haven assets are CC0 (<https://polyhaven.com/license>, verified).

| File | Asset | Authors | Used for |
| --- | --- | --- | --- |
| `assets/textures/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr` | [Kloofendal 48d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | Greg Zaal (photography), Jarod Guest (pure-sky edit) | Daytime sky and ambient light |

## Original work made for this project

- **Characters.** Nadia Ferro and Cal Okoye (`assets/characters/*.glb`) are
  modelled, rigged, textured and animated by the Python scripts in
  `tools/blender/` (Blender's `bpy` module). Their clothing prints, such as
  the floral shirt and denim, are generated procedurally by the same scripts.
  Rebuild them with
  `/opt/bpyenv/bin/python tools/blender/build_characters.py`.
- **Level, materials and water shader.** `tools/godot/build_sandbox.gd`
  generates the sandbox level and materials; `assets/shaders/water.gdshader`
  is original.
- **All GDScript code** in `src/`, `tests/` and `tools/` is original to this
  project.

Names, places and the "Salt & Neon" title are fictional. Nothing is taken from
any existing game.

## Engine and bundled software

- **Godot Engine 4.7.2**, MIT License, © Juan Linietsky, Ariel Manzur and Godot
  Engine contributors (<https://godotengine.org/license>). The engine is not
  stored in this repository. Its own third-party components ship with it and
  are listed in its `COPYRIGHT.txt`, including:
  - **Jolt Physics** (MIT, © Jorrit Rouwe), used here as the 3D physics engine.
  - **Open Sans** (SIL OFL 1.1), Godot's built-in default font, used by `Label3D`
    signs and the debug overlay.
- **Blender 5 `bpy`** (GPL-2.0-or-later) is only a build tool. Its GPL does not
  extend to the assets it outputs (<https://www.blender.org/about/license/>).

## Planned sources for later phases

These are not used yet and will be logged here when files are added:

- Kenney (<https://kenney.nl>), CC0. Starter kits on GitHub
  (`KenneyNL/Starter-Kit-*`) are CC0 art with MIT code.
- Quaternius (<https://quaternius.com>), CC0.
