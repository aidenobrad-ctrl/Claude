"""Build the protagonists' .glb files.

Usage (bpy module, Blender 5.x):
    python tools/blender/build_characters.py [--preview] [--only nadia]

Writes assets/characters/<name>.glb (+ textures/) relative to the Godot
project root, and with --preview also renders PNG previews (Cycles, CPU) into
tools/blender/previews/.
"""

import argparse
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import anim_library  # noqa: E402
import character_gen as cg  # noqa: E402

PROJECT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJECT, "assets", "characters")
PREVIEW_DIR = os.path.join(HERE, "previews")

# --------------------------------------------------------------------------
# Character specs. Radii are (x, y) in metres for a 1.80 m reference body and
# scale with height. Colours are sRGB.
# --------------------------------------------------------------------------

NADIA = {
    "name": "nadia",
    "height": 1.68,
    "shoulder_half": 0.168,
    "hip_half": 0.094,
    "head_radii": (0.084, 0.1, 0.114),
    "jaw_narrow": 0.8,
    "hair": "ponytail",
    "earrings": True,
    "sunglasses_on_head": True,
    "radii": {
        "pelvis": (0.168, 0.118), "waist": (0.125, 0.092), "chest": (0.152, 0.112), "upper_chest": (0.158, 0.1),
        "neck": (0.05, 0.05), "shoulder": (0.058, 0.058), "upper_arm": (0.05, 0.05), "bicep": (0.045, 0.045),
        "elbow": (0.036, 0.036), "forearm": (0.038, 0.036), "wrist": (0.029, 0.026), "palm": (0.042, 0.018),
        "fingers": (0.032, 0.014), "thumb": (0.012, 0.012), "hip": (0.094, 0.094), "thigh": (0.083, 0.083),
        "knee": (0.053, 0.053), "calf": (0.056, 0.056), "ankle": (0.036, 0.036), "heel": (0.038, 0.038),
        "ball": (0.044, 0.03), "toe": (0.038, 0.026),
    },
    "outfit": {
        "sleeve": 0.0, "pants_top": 1.0, "neckline": 0.07,
        "pants_len_thigh": 0.42, "shoe_top": 0.115,
    },
    "palette": {
        "Skin": ((0.80, 0.58, 0.44), 0.55, 0.0),
        "Shirt": ((0.96, 0.40, 0.45), 0.8, 0.0),
        "Pants": ((1.0, 1.0, 1.0), 0.85, 0.0),
        "Shoes": ((0.93, 0.93, 0.91), 0.6, 0.0),
        "Sole": ((0.98, 0.50, 0.32), 0.7, 0.0),
        "Socks": ((0.95, 0.95, 0.95), 0.9, 0.0),
        "Hair": ((0.10, 0.065, 0.05), 0.55, 0.0),
        "EyeWhite": ((0.95, 0.95, 0.93), 0.3, 0.0),
        "Iris": ((0.22, 0.13, 0.07), 0.2, 0.0),
        "Lips": ((0.66, 0.32, 0.33), 0.5, 0.0),
        "Accent": ((0.98, 0.35, 0.62), 0.5, 0.0),
        "Gold": ((0.96, 0.76, 0.36), 0.3, 1.0),
        "Lens": ((0.04, 0.04, 0.06), 0.08, 0.2),
    },
    "textures": {"Pants": {"kind": "denim", "base": (0.30, 0.42, 0.62)}},
}

CAL = {
    "name": "cal",
    "height": 1.87,
    "shoulder_half": 0.2,
    "hip_half": 0.096,
    "head_radii": (0.092, 0.107, 0.12),
    "jaw_narrow": 0.88,
    "hair": "buzz",
    "beard": True,
    "chain": True,
    "watch": True,
    "radii": {
        "pelvis": (0.162, 0.122), "waist": (0.158, 0.118), "chest": (0.182, 0.128), "upper_chest": (0.196, 0.12),
        "neck": (0.066, 0.066), "shoulder": (0.076, 0.076), "upper_arm": (0.064, 0.064), "bicep": (0.06, 0.06),
        "elbow": (0.046, 0.046), "forearm": (0.048, 0.046), "wrist": (0.036, 0.033), "palm": (0.05, 0.022),
        "fingers": (0.038, 0.017), "thumb": (0.015, 0.015), "hip": (0.096, 0.096), "thigh": (0.09, 0.09),
        "knee": (0.061, 0.061), "calf": (0.063, 0.063), "ankle": (0.043, 0.043), "heel": (0.044, 0.044),
        "ball": (0.051, 0.034), "toe": (0.044, 0.029),
    },
    "outfit": {
        "sleeve": 0.55, "pants_top": 0.985, "neckline": 0.05, "pants_len_thigh": 2.0, "shoe_top": 0.125,
    },
    "palette": {
        "Skin": ((0.36, 0.22, 0.155), 0.5, 0.0),
        "Shirt": ((1.0, 1.0, 1.0), 0.8, 0.0),
        "Pants": ((0.74, 0.64, 0.47), 0.85, 0.0),
        "Shoes": ((0.33, 0.19, 0.11), 0.45, 0.0),
        "Sole": ((0.14, 0.1, 0.08), 0.8, 0.0),
        "Socks": ((0.2, 0.2, 0.2), 0.9, 0.0),
        "Hair": ((0.045, 0.035, 0.035), 0.7, 0.0),
        "EyeWhite": ((0.94, 0.93, 0.9), 0.3, 0.0),
        "Iris": ((0.12, 0.07, 0.04), 0.2, 0.0),
        "Lips": ((0.30, 0.17, 0.14), 0.5, 0.0),
        "Accent": ((0.2, 0.2, 0.2), 0.5, 0.0),
        "Gold": ((0.96, 0.76, 0.36), 0.3, 1.0),
        "Lens": ((0.04, 0.04, 0.06), 0.08, 0.2),
    },
    "textures": {
        "Shirt": {"kind": "floral", "base": (0.08, 0.52, 0.55), "petal": (0.98, 0.52, 0.42), "petal2": (0.98, 0.95, 0.88), "leaf": (0.05, 0.32, 0.24)},
    },
}

SPECS = {"nadia": NADIA, "cal": CAL}
PREVIEW_POSES = [("idle", 0, 0), ("idle", 0, 90), ("idle", 0, 210), ("run", 6, 60)]


def export_glb(arm, mesh, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_skins=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_anim_single_armature=True,
    )


def render_preview(arm, mesh, name, poses):
    """Cycles CPU previews: list of (action, frame, yaw_degrees)."""
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x = 420
    scene.render.resolution_y = 640
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.8, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    cg.link(sun)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 50
    cg.link(cam)
    scene.camera = cam
    h = mesh.dimensions.z
    out = []
    for action_name, frame, yaw in poses:
        arm.animation_data.action = bpy.data.actions[action_name]
        scene.frame_set(frame)
        r = 4.6
        a = math.radians(yaw)
        cam.location = Vector((math.sin(a) * r, -math.cos(a) * r, h * 0.55))
        d = Vector((0, 0, h * 0.5)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(PREVIEW_DIR, f"{name}_{action_name}_{frame}_{yaw}.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        out.append(path)
    arm.animation_data.action = None
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", action="store_true")
    ap.add_argument("--only", default="")
    args = ap.parse_args(sys.argv[1:])
    os.makedirs(OUT_DIR, exist_ok=True)
    report = {}
    for key, spec in SPECS.items():
        if args.only and key != args.only:
            continue
        cg.reset_scene()
        arm, mesh, _joints = cg.build_character(spec, OUT_DIR)
        anim_library.bake_all(arm)
        tris = cg.triangle_count(mesh)
        path = os.path.join(OUT_DIR, f"{key}.glb")
        export_glb(arm, mesh, path)
        report[key] = {
            "triangles": tris,
            "height_m": round(mesh.dimensions.z, 3),
            "materials": [m.name for m in mesh.data.materials],
            "clips": {n: {"frames": f, "loop": lp} for n, (_fn, f, lp) in anim_library.CLIPS.items()},
            "glb_bytes": os.path.getsize(path),
        }
        print(f"[build] {key}: {tris} tris, {mesh.dimensions.z:.2f} m -> {path}")
        if args.preview:
            render_preview(arm, mesh, key, PREVIEW_POSES)
    with open(os.path.join(OUT_DIR, "build_report.json"), "w") as fh:
        json.dump(report, fh, indent=2)


if __name__ == "__main__":
    main()
