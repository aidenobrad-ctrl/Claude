"""Procedural humanoid character generator for Salt & Neon.

Builds an original, stylized low-poly human in Blender from a parameter spec:
  * body mesh from a Skin-modifier skeleton (smoothed with Subdivision)
  * separate head with simple face, hair and accessories
  * humanoid armature whose bone names follow Godot's SkeletonProfileHumanoid
    (Hips, Spine, Chest, UpperChest, Neck, Head, LeftUpperArm, ...), so other
    animation sets can be retargeted later with a BoneMap
  * clothing assigned as material regions on the body (shirt, pants, shoes)
  * procedural textures (floral print, denim) drawn with numpy

Coordinate convention while building: Blender Z up, the character faces -Y,
its left side is +X. The glTF exporter converts to Y up / +Z forward, which is
what Godot expects for imported models (Vector3.MODEL_FRONT).

Run through build_characters.py with the `bpy` Python module (Blender 5.x).
"""

import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

FORWARD = Vector((0.0, -1.0, 0.0))
UP = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------
# Scene helpers
# --------------------------------------------------------------------------


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.unit_settings.system = "METRIC"


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def set_active(obj, select_only=True):
    if select_only:
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def mesh_from_bmesh(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def apply_all_modifiers(obj):
    """Bake the evaluated mesh (all modifiers) into a fresh mesh datablock."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = obj.data
    obj.modifiers.clear()
    obj.data = me
    bpy.data.meshes.remove(old)


# --------------------------------------------------------------------------
# Proportions
# --------------------------------------------------------------------------


def build_joints(spec):
    """Return joint positions (Vector) for a body spec. Reference height 1.80 m."""
    s = spec["height"] / 1.80
    sh_x = spec.get("shoulder_half", 0.185)
    hip_x = spec.get("hip_half", 0.092)
    arm_angle = math.radians(spec.get("arm_angle", 45.0))  # A-pose, from vertical

    j = {}
    j["root"] = Vector((0, 0, 0))
    j["pelvis"] = Vector((0, 0.0, 0.97))
    j["spine"] = Vector((0, 0.005, 1.08))
    j["chest"] = Vector((0, 0.0, 1.22))
    j["upper_chest"] = Vector((0, 0.005, 1.36))
    j["neck"] = Vector((0, 0.012, 1.485))
    j["head"] = Vector((0, 0.005, 1.585))
    j["head_top"] = Vector((0, 0.0, 1.80))
    for side, sx in (("l", 1.0), ("r", -1.0)):
        j[f"clav_{side}"] = Vector((0.025 * sx, -0.005, 1.445))
        sh = Vector((sh_x * sx, 0.012, 1.432))
        d = Vector((math.sin(arm_angle) * sx, 0.0, -math.cos(arm_angle)))
        j[f"shoulder_{side}"] = sh
        j[f"elbow_{side}"] = sh + d * 0.285
        j[f"wrist_{side}"] = sh + d * (0.285 + 0.255)
        j[f"hand_{side}"] = sh + d * (0.285 + 0.255 + 0.18)
        j[f"hip_{side}"] = Vector((hip_x * sx, 0.0, 0.925))
        j[f"knee_{side}"] = Vector(((hip_x + 0.006) * sx, -0.015, 0.505))
        j[f"ankle_{side}"] = Vector(((hip_x + 0.008) * sx, 0.03, 0.085))
        j[f"ball_{side}"] = Vector(((hip_x + 0.013) * sx, -0.10, 0.028))
        j[f"toe_{side}"] = Vector(((hip_x + 0.016) * sx, -0.17, 0.024))
        j[f"heel_{side}"] = Vector(((hip_x + 0.008) * sx, 0.07, 0.035))
    for k in j:
        j[k] = j[k] * s
    return j


# Bone table: name, head joint, tail joint, parent
BONES = [
    ("Root", None, None, None),
    ("Hips", "pelvis", "spine", "Root"),
    ("Spine", "spine", "chest", "Hips"),
    ("Chest", "chest", "upper_chest", "Spine"),
    ("UpperChest", "upper_chest", "neck", "Chest"),
    ("Neck", "neck", "head", "UpperChest"),
    ("Head", "head", "head_top", "Neck"),
]
for _S, _s in (("Left", "l"), ("Right", "r")):
    BONES += [
        (f"{_S}Shoulder", f"clav_{_s}", f"shoulder_{_s}", "UpperChest"),
        (f"{_S}UpperArm", f"shoulder_{_s}", f"elbow_{_s}", f"{_S}Shoulder"),
        (f"{_S}LowerArm", f"elbow_{_s}", f"wrist_{_s}", f"{_S}UpperArm"),
        (f"{_S}Hand", f"wrist_{_s}", f"hand_{_s}", f"{_S}LowerArm"),
        (f"{_S}UpperLeg", f"hip_{_s}", f"knee_{_s}", "Hips"),
        (f"{_S}LowerLeg", f"knee_{_s}", f"ankle_{_s}", f"{_S}UpperLeg"),
        (f"{_S}Foot", f"ankle_{_s}", f"ball_{_s}", f"{_S}LowerLeg"),
        (f"{_S}Toes", f"ball_{_s}", f"toe_{_s}", f"{_S}Foot"),
    ]


def build_armature(name, joints):
    arm_data = bpy.data.armatures.new(name + "_Armature")
    arm = link(bpy.data.objects.new("Armature", arm_data))
    set_active(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    for bname, h, t, parent in BONES:
        b = eb.new(bname)
        if bname == "Root":
            b.head = Vector((0, 0, 0))
            b.tail = Vector((0, 0, 0.2))
        else:
            b.head = joints[h]
            b.tail = joints[t]
        # Roll: local Z points forward for most bones (so local X is the
        # lateral hinge axis); bones that point forward (feet) use Z = up.
        d = (b.tail - b.head).normalized()
        if abs(d.dot(FORWARD)) > 0.7:
            b.align_roll(UP)
        else:
            b.align_roll(FORWARD)
        if parent:
            b.parent = eb[parent]
            if (b.head - eb[parent].tail).length < 1e-4:
                b.use_connect = True
        b.use_deform = bname != "Root"
    bpy.ops.object.mode_set(mode="OBJECT")
    arm_data.display_type = "STICK"
    return arm


# --------------------------------------------------------------------------
# Body mesh (Skin modifier)
# --------------------------------------------------------------------------


def lerp(a, b, t):
    return a + (b - a) * t


def build_body(spec, joints):
    """Skin-modifier body: torso, arms with mitten hands, legs with feet."""
    r = spec["radii"]
    s = spec["height"] / 1.80
    verts = []  # (position, (rx, ry))
    edges = []

    # Subdivision shrinks the skin hull to roughly 70-75% of the requested
    # radius, so compensate to keep the spec values in real-world metres.
    hull_k = spec.get("hull_comp", 1.36) * s

    def add(p, rad):
        verts.append((p, (rad[0] * hull_k, rad[1] * hull_k)))
        return len(verts) - 1

    def chain(ids):
        for a, b in zip(ids, ids[1:]):
            edges.append((a, b))

    J = joints
    pelvis = add(J["pelvis"], r["pelvis"])
    waist = add(lerp(J["spine"], J["chest"], 0.35), r["waist"])
    chest = add(J["chest"] + Vector((0, -0.005 * s, 0)), r["chest"])
    upper = add(J["upper_chest"] + Vector((0, 0.0, 0.01 * s)), r["upper_chest"])
    neck0 = add(J["neck"] + Vector((0, 0, 0.0)), r["neck"])
    neck1 = add(lerp(J["neck"], J["head"], 0.9), r["neck"])
    chain([pelvis, waist, chest, upper, neck0, neck1])

    for side in ("l", "r"):
        sx = 1.0 if side == "l" else -1.0
        sh = J[f"shoulder_{side}"]
        el = J[f"elbow_{side}"]
        wr = J[f"wrist_{side}"]
        ha = J[f"hand_{side}"]
        d = (ha - wr).normalized()
        shoulder_cap = add(lerp(J[f"clav_{side}"], sh, 0.55) + Vector((0, 0, 0.012 * s)), r["shoulder"])
        s1 = add(sh, r["upper_arm"])
        s2 = add(lerp(sh, el, 0.55), r["bicep"])
        e = add(el, r["elbow"])
        f1 = add(lerp(el, wr, 0.4), r["forearm"])
        w = add(wr, r["wrist"])
        palm = add(lerp(wr, ha, 0.42), r["palm"])
        tip = add(lerp(wr, ha, 0.92), r["fingers"])
        chain([upper, shoulder_cap, s1, s2, e, f1, w, palm, tip])
        thumb = add(wr + d * 0.05 * s + FORWARD * 0.035 * s + Vector((0, 0, 0.0)), r["thumb"])
        edges.append((w, thumb))

        hp = J[f"hip_{side}"]
        kn = J[f"knee_{side}"]
        an = J[f"ankle_{side}"]
        h0 = add(hp + Vector((0.006 * sx * s, 0, 0.02 * s)), r["hip"])
        t1 = add(lerp(hp, kn, 0.4), r["thigh"])
        k = add(kn, r["knee"])
        c1 = add(lerp(kn, an, 0.3), r["calf"])
        a = add(an + Vector((0, 0, 0.012 * s)), r["ankle"])
        heel = add(J[f"heel_{side}"] + Vector((0, 0, 0.008 * s)), r["heel"])
        ball = add(J[f"ball_{side}"] + Vector((0, 0, 0.012 * s)), r["ball"])
        toe = add(J[f"toe_{side}"] + Vector((0, 0, 0.012 * s)), r["toe"])
        chain([pelvis, h0, t1, k, c1, a, ball, toe])
        edges.append((a, heel))

    me = bpy.data.meshes.new("Body")
    me.from_pydata([v[0] for v in verts], edges, [])
    obj = link(bpy.data.objects.new("Body", me))
    skin = obj.modifiers.new("Skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.6
    sv = me.skin_vertices[0].data
    for i, (_p, rad) in enumerate(verts):
        sv[i].radius = rad
        sv[i].use_root = i == pelvis
    sub = obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = spec.get("subdiv", 2)
    sub.render_levels = sub.levels
    apply_all_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


# --------------------------------------------------------------------------
# Head, face, hair, accessories (rigid, weighted to Head)
# --------------------------------------------------------------------------


def ellipsoid(name, center, radii, segs=16, rings=10, deform=None, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
        if deform:
            p = deform(p)
        if rot is not None:
            p = Euler(rot).to_matrix() @ p
        v.co = p + center
    obj = mesh_from_bmesh(name, bm)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def tube(name, points, radii, segs=8, cap=True):
    """Tapered tube through points (list of Vector) with per-point radius."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(points):
        if i < len(points) - 1:
            d = (points[i + 1] - p).normalized()
        else:
            d = (p - points[i - 1]).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a).normalized()
        ring = []
        for k in range(segs):
            ang = 2 * math.pi * k / segs
            ring.append(bm.verts.new(p + (a * math.cos(ang) + b * math.sin(ang)) * radii[i]))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(segs):
            bm.faces.new((r0[k], r0[(k + 1) % segs], r1[(k + 1) % segs], r1[k]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_from_bmesh(name, bm)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def torus(name, center, major, minor, axis="Z", segs=16, rsegs=6, rot=None):
    bm = bmesh.new()
    rings = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        ring = []
        for k in range(rsegs):
            b = 2 * math.pi * k / rsegs
            x = (major + minor * math.cos(b)) * math.cos(a)
            y = (major + minor * math.cos(b)) * math.sin(a)
            z = minor * math.sin(b)
            if axis == "X":
                p = Vector((z, x, y))
            elif axis == "Y":
                p = Vector((x, z, y))
            else:
                p = Vector((x, y, z))
            if rot is not None:
                p = Euler(rot).to_matrix() @ p
            ring.append(bm.verts.new(center + p))
        rings.append(ring)
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % segs]
        for k in range(rsegs):
            bm.faces.new((r0[k], r0[(k + 1) % rsegs], r1[(k + 1) % rsegs], r1[k]))
    obj = mesh_from_bmesh(name, bm)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def box(name, center, size, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if rot is not None:
            p = Euler(rot).to_matrix() @ p
        v.co = p + center
    return mesh_from_bmesh(name, bm)


def build_head(spec, joints, mats):
    """Returns list of (object, material_name) rigidly attached to Head."""
    s = spec["height"] / 1.80
    hc = joints["head"] + Vector((0, -0.012 * s, 0.095 * s))  # head center
    hr = Vector(spec.get("head_radii", (0.088, 0.104, 0.118))) * s
    jaw = spec.get("jaw_narrow", 0.82)

    def head_shape(p):
        # narrow the jaw, push chin forward a touch, flatten the back of the skull
        if p.z < 0:
            t = min(1.0, -p.z / hr.z)
            p.x *= lerp(1.0, jaw, t)
            p.y *= lerp(1.0, 0.9, t)
            p.y -= 0.012 * s * t
        if p.y > 0:
            p.y *= 0.93
        return p

    parts = []
    head = ellipsoid("Head", hc, hr, 20, 14, head_shape)
    parts.append((head, "Skin"))

    # Nose
    nose = tube(
        "Nose",
        [hc + Vector((0, -hr.y * 0.88, -0.005 * s)), hc + Vector((0, -hr.y * 1.12, -0.03 * s))],
        [0.016 * s, 0.011 * s],
        segs=6,
    )
    parts.append((nose, "Skin"))
    # Ears
    for sx in (1, -1):
        ear = ellipsoid("Ear", hc + Vector((sx * hr.x * 0.97, 0.005 * s, -0.005 * s)), Vector((0.012, 0.024, 0.032)) * s, 8, 6)
        parts.append((ear, "Skin"))
    # Eyes: white + iris, brows
    eye_y = -hr.y * 0.83
    for sx in (1, -1):
        ec = hc + Vector((sx * 0.034 * s, eye_y, 0.018 * s))
        parts.append((ellipsoid("EyeWhite", ec, Vector((0.016, 0.008, 0.011)) * s, 10, 6), "EyeWhite"))
        parts.append((ellipsoid("Iris", ec + Vector((0, -0.006 * s, 0)), Vector((0.0085, 0.004, 0.009)) * s, 8, 6), "Iris"))
        brow = box("Brow", ec + Vector((sx * 0.002 * s, -0.004 * s, 0.022 * s)), Vector((0.017, 0.004, 0.0035)) * s, rot=(0, sx * math.radians(-6), 0))
        parts.append((brow, "Hair"))
    # Mouth
    mouth = ellipsoid("Mouth", hc + Vector((0, -hr.y * 0.8, -0.05 * s)), Vector((0.02, 0.006, 0.0045)) * s, 10, 6)
    parts.append((mouth, "Lips"))

    # Hair
    style = spec.get("hair", "short")
    if style in ("ponytail", "short", "buzz"):
        thick = {"ponytail": 1.07, "short": 1.05, "buzz": 1.025}[style]
        hair_r = Vector((hr.x * thick, hr.y * thick, hr.z * thick))
        cut_front = {"ponytail": 0.30, "short": 0.40, "buzz": 0.45}[style]

        def hair_shape(p):
            p = head_shape(p.copy())
            return p

        cap = ellipsoid("HairCap", hc + Vector((0, 0.004 * s, 0.006 * s)), hair_r, 20, 14, hair_shape)
        # remove faces below the hairline (front higher than back)
        bm = bmesh.new()
        bm.from_mesh(cap.data)
        kill = []
        for f in bm.faces:
            c = f.calc_center_median() - hc
            front = max(0.0, -c.y / hr.y)  # 0 back .. 1 front
            side = abs(c.x) / hr.x
            limit = lerp(-0.62, cut_front, front) * hr.z
            if side > 0.85 and front < 0.5:
                limit = min(limit, -0.1 * hr.z)
            if c.z < limit:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(cap.data)
        bm.free()
        cap.data.update()
        parts.append((cap, "Hair"))
    if style == "ponytail":
        base = hc + Vector((0, hr.y * 0.95, 0.04 * s))
        pts = [base + Vector((0, 0.02 * s, 0.0)), base + Vector((0, 0.06 * s, -0.05 * s)), base + Vector((0, 0.07 * s, -0.13 * s)), base + Vector((0, 0.05 * s, -0.22 * s))]
        parts.append((tube("Ponytail", pts, [0.03 * s, 0.035 * s, 0.028 * s, 0.01 * s], segs=8), "Hair"))
        parts.append((torus("HairTie", base + Vector((0, 0.022 * s, 0.0)), 0.026 * s, 0.006 * s, axis="Y", segs=12, rsegs=5), "Accent"))
    if spec.get("beard"):

        def beard_shape(p):
            return head_shape(p.copy())

        beard = ellipsoid("Beard", hc + Vector((0, -0.004 * s, 0.0)), hr * 1.035, 20, 14, beard_shape)
        bm = bmesh.new()
        bm.from_mesh(beard.data)
        kill = []
        for f in bm.faces:
            c = f.calc_center_median() - hc
            front = -c.y / hr.y
            # short boxed beard along the jaw and chin
            keep = c.z < -0.5 * hr.z and front > 0.1 and c.z > -1.05 * hr.z
            # leave the mouth and lower lip open
            if abs(c.x) < 0.03 * s and c.z > -0.075 * s and front > 0.55:
                keep = False
            if not keep:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(beard.data)
        bm.free()
        parts.append((beard, "Hair"))
    if spec.get("earrings"):
        for sx in (1, -1):
            ec = hc + Vector((sx * hr.x * 1.0, -0.002 * s, -0.05 * s))
            parts.append((torus("Earring", ec, 0.014 * s, 0.0025 * s, axis="X", segs=12, rsegs=4), "Gold"))
    if spec.get("sunglasses_on_head"):
        gc = hc + Vector((0, -hr.y * 0.55, hr.z * 0.78))
        for sx in (1, -1):
            lens = ellipsoid("Lens", gc + Vector((sx * 0.033 * s, 0, 0)), Vector((0.022, 0.006, 0.015)) * s, 10, 6, rot=(math.radians(-35), 0, 0))
            parts.append((lens, "Lens"))
        bridge = box("Bridge", gc + Vector((0, 0, 0.004 * s)), Vector((0.03, 0.003, 0.003)) * s)
        parts.append((bridge, "Gold"))
    return parts


def build_accessories(spec, joints):
    """Returns list of (object, material, bone) for rigid accessories."""
    s = spec["height"] / 1.80
    out = []
    if spec.get("chain"):
        c = joints["neck"] + Vector((0, -0.006 * s, -0.02 * s))
        ch = torus("Chain", c, 0.062 * s, 0.0045 * s, axis="Z", segs=20, rsegs=4, rot=(math.radians(-22), 0, 0))
        out.append((ch, "Gold", "UpperChest"))
    if spec.get("watch"):
        w = joints["wrist_l"]
        d = (joints["hand_l"] - w).normalized()
        c = w - d * 0.035 * s
        wt = torus("Watch", Vector((0, 0, 0)), 0.036 * s, 0.008 * s, axis="Z", segs=12, rsegs=4)
        # orient ring around the forearm axis
        wt.rotation_mode = "QUATERNION"
        wt.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
        wt.location = c
        out.append((wt, "Gold", "LeftLowerArm"))
    return out


# --------------------------------------------------------------------------
# Materials & procedural textures
# --------------------------------------------------------------------------


def _save_image(name, rgba, out_dir):
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    img.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    path = os.path.join(out_dir, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def _srgb_to_linear(c):
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def tex_floral(name, base, petal, petal2, leaf, out_dir, size=512, seed=3):
    """Tileable tropical floral print (hibiscus + leaves), drawn analytically."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    img = np.zeros((size, size, 3), np.float32)
    img[:] = base

    def wrapped(cx, cy):
        dx = (xx - cx + 0.5) % 1.0 - 0.5
        dy = (yy - cy + 0.5) % 1.0 - 0.5
        return dx, dy

    # leaves first (behind flowers)
    for _ in range(14):
        cx, cy = rng.random(2)
        ang = rng.random() * math.pi
        dx, dy = wrapped(cx, cy)
        u = dx * math.cos(ang) + dy * math.sin(ang)
        v = -dx * math.sin(ang) + dy * math.cos(ang)
        L = 0.09 + 0.05 * rng.random()
        width = 0.035 * np.sqrt(np.clip(1 - (u / L) ** 2, 0, 1))
        m = (np.abs(v) < width) & (np.abs(u) < L)
        vein = np.abs(v) < 0.003
        img[m] = leaf
        img[m & vein] = np.array(leaf) * 0.6
    # hibiscus flowers
    for i in range(10):
        cx, cy = rng.random(2)
        rad = 0.045 + 0.03 * rng.random()
        rot = rng.random() * math.tau
        dx, dy = wrapped(cx, cy)
        r = np.sqrt(dx * dx + dy * dy)
        th = np.arctan2(dy, dx) + rot
        petal_r = rad * (0.75 + 0.25 * np.cos(5 * th)) ** 0.8
        m = r < petal_r
        col = petal if i % 3 else petal2
        img[m] = col
        img[m & (r < petal_r * 0.35)] = np.array(col) * 0.65
        img[r < rad * 0.12] = (0.98, 0.85, 0.3)
    rgba = np.concatenate([_srgb_to_linear(img), np.ones((size, size, 1), np.float32)], axis=2)
    return _save_image(name, rgba, out_dir)


def tex_denim(name, base, out_dir, size=256, seed=5):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size]
    twill = ((xx + yy) % 4 < 2).astype(np.float32)
    noise = rng.random((size, size)).astype(np.float32)
    shade = 0.85 + 0.1 * twill + 0.08 * (noise - 0.5)
    img = np.array(base, np.float32)[None, None, :] * shade[..., None]
    img = np.clip(img + (noise[..., None] > 0.985) * 0.25, 0, 1)
    rgba = np.concatenate([_srgb_to_linear(img), np.ones((size, size, 1), np.float32)], axis=2)
    return _save_image(name, rgba, out_dir)


def make_material(name, color, rough=0.7, metal=0.0, image=None, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*_srgb_to_linear(color[:3]).tolist(), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if image is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = image
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    return m


# --------------------------------------------------------------------------
# Body material regions & UVs
# --------------------------------------------------------------------------


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length, t


def classify_point(p, joints):
    """Return (part, t) for the body part nearest to p."""
    segs = {
        "torso": [("pelvis", "spine"), ("spine", "chest"), ("chest", "upper_chest"), ("upper_chest", "neck")],
        "neck": [("neck", "head")],
    }
    for side in ("l", "r"):
        segs[f"clav_{side}"] = [(f"clav_{side}", f"shoulder_{side}")]
        segs[f"uarm_{side}"] = [(f"shoulder_{side}", f"elbow_{side}")]
        segs[f"farm_{side}"] = [(f"elbow_{side}", f"wrist_{side}")]
        segs[f"hand_{side}"] = [(f"wrist_{side}", f"hand_{side}")]
        segs[f"thigh_{side}"] = [(f"hip_{side}", f"knee_{side}")]
        segs[f"shin_{side}"] = [(f"knee_{side}", f"ankle_{side}")]
        segs[f"foot_{side}"] = [(f"heel_{side}", f"ankle_{side}"), (f"ankle_{side}", f"ball_{side}"), (f"ball_{side}", f"toe_{side}")]
    best = (1e9, None, 0.0)
    for part, lst in segs.items():
        for a, b in lst:
            d, t = _seg_dist(p, joints[a], joints[b])
            if d < best[0]:
                best = (d, part, t)
    return best[1], best[2]


def assign_body_materials(body, spec, joints, slot_index):
    """Pick a clothing material per face from the outfit rules in the spec."""
    outfit = spec["outfit"]
    s = spec["height"] / 1.80
    me = body.data
    for poly in me.polygons:
        c = body.matrix_world @ poly.center
        part, t = classify_point(c, joints)
        z = c.z / s
        mat = "Skin"
        if part == "torso" or part.startswith("clav"):
            if z < outfit["pants_top"]:
                mat = "Pants"
            elif z < outfit.get("shirt_bottom", 0.0):
                mat = "Skin"
            else:
                mat = "Shirt"
            # neckline (scoop) for tank tops / open collars
            neck_open = outfit.get("neckline", 0.0)
            if neck_open and z > 1.40 - neck_open and c.y < 0 and abs(c.x) < 0.09 * s:
                mat = "Skin"
        elif part == "neck":
            mat = "Skin"
        elif part.startswith("uarm"):
            mat = "Shirt" if t < outfit["sleeve"] else "Skin"
        elif part.startswith("farm"):
            mat = "Shirt" if outfit["sleeve"] > 1.0 + t else "Skin"
        elif part.startswith("hand"):
            mat = "Skin"
        elif part.startswith("thigh"):
            mat = "Pants" if t < outfit["pants_len_thigh"] else "Skin"
        elif part.startswith("shin"):
            if z < outfit.get("sock_top", 0.0):
                mat = "Socks"
            else:
                mat = "Pants" if outfit["pants_len_thigh"] > 1.0 + t else "Skin"
        elif part.startswith("foot"):
            mat = "Shoes"
        if part.startswith("foot") or z < outfit.get("shoe_top", 0.12):
            mat = "Shoes" if z < outfit.get("shoe_top", 0.12) else mat
            if part.startswith("foot") and z < 0.04:
                mat = "Sole"
        poly.material_index = slot_index[mat]


def cylindrical_uvs(obj, joints, spec, scale=1.0):
    """Per-part cylindrical UV projection (good enough for prints/noise)."""
    me = obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    s = spec["height"] / 1.80
    for poly in me.polygons:
        c = obj.matrix_world @ poly.center
        part, _t = classify_point(c, joints)
        for li in poly.loop_indices:
            v = obj.matrix_world @ me.vertices[me.loops[li].vertex_index].co
            if part.startswith(("uarm", "farm", "hand")):
                side = part[-1]
                a = joints[f"shoulder_{side}"]
                b = joints[f"hand_{side}"]
                axis = (b - a).normalized()
                rel = v - a
                along = rel.dot(axis)
                perp = rel - axis * along
                ref = FORWARD - axis * FORWARD.dot(axis)
                ang = math.atan2(axis.cross(ref.normalized()).dot(perp), ref.normalized().dot(perp))
                u = ang / math.tau * 0.35 + (0.5 if side == "l" else 0.0)
                vv = along
            else:
                cx = 0.0
                if part.startswith(("thigh", "shin", "foot")):
                    side = part[-1]
                    cx = joints[f"hip_{side}"].x
                ang = math.atan2(v.x - cx, -v.y)
                circ = 1.0 if part == "torso" else 0.5
                u = ang / math.tau * circ
                vv = v.z
            uv[li].uv = (u * scale / s, vv * scale / s)


# --------------------------------------------------------------------------
# Assembly
# --------------------------------------------------------------------------

MATERIAL_ORDER = ["Skin", "Shirt", "Pants", "Shoes", "Sole", "Socks", "Hair", "EyeWhite", "Iris", "Lips", "Accent", "Gold", "Lens"]


def build_character(spec, out_dir):
    # Source PNGs stay outside the Godot project; the .glb embeds them.
    tex_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_textures")
    os.makedirs(tex_dir, exist_ok=True)
    joints = build_joints(spec)
    arm = build_armature(spec["name"], joints)

    # Materials
    pal = spec["palette"]
    images = {}
    for slot, tdef in spec.get("textures", {}).items():
        if tdef["kind"] == "floral":
            images[slot] = tex_floral(f"{spec['name']}_{slot.lower()}_print", tdef["base"], tdef["petal"], tdef["petal2"], tdef["leaf"], tex_dir)
        elif tdef["kind"] == "denim":
            images[slot] = tex_denim(f"{spec['name']}_{slot.lower()}_denim", tdef["base"], tex_dir)
    mats = {}
    for mname in MATERIAL_ORDER:
        col, rough, metal = pal.get(mname, ((1, 0, 1), 0.6, 0.0))
        mats[mname] = make_material(f"{spec['name']}_{mname}", col, rough, metal, images.get(mname))
    slot_index = {m: i for i, m in enumerate(MATERIAL_ORDER)}

    body = build_body(spec, joints)
    for mname in MATERIAL_ORDER:
        body.data.materials.append(mats[mname])
    assign_body_materials(body, spec, joints, slot_index)
    cylindrical_uvs(body, joints, spec, scale=spec.get("uv_scale", 2.0))

    # Skin the body with bone heat
    set_active(body)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Rigid parts
    rigid = [(o, m, "Head") for (o, m) in build_head(spec, joints, mats)]
    rigid += build_accessories(spec, joints)
    for obj, mname, bone in rigid:
        # bake object transform into mesh
        obj.data.transform(obj.matrix_basis)
        obj.matrix_basis.identity()
        obj.data.materials.clear()
        for mn in MATERIAL_ORDER:
            obj.data.materials.append(mats[mn])
        for p in obj.data.polygons:
            p.material_index = slot_index[mname]
        if not obj.data.uv_layers:
            obj.data.uv_layers.new(name="UVMap")
        vg = obj.vertex_groups.new(name=bone)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")

    # Join everything into one skinned mesh (fewer draw calls in Godot)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for obj, _m, _b in rigid:
        obj.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = spec["name"].capitalize() + "_Mesh"
    # remove unused material slots
    used = sorted({p.material_index for p in body.data.polygons})
    remap = {old: new for new, old in enumerate(used)}
    keep = [body.data.materials[i] for i in used]
    old_idx = [p.material_index for p in body.data.polygons]
    body.data.materials.clear()
    for m in keep:
        body.data.materials.append(m)
    for p, oi in zip(body.data.polygons, old_idx):
        p.material_index = remap[oi]

    # parent rigid verts too (body already has the armature modifier)
    return arm, body, joints


def triangle_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)
