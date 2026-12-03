"""Procedural animation library for the Salt & Neon humanoid rig.

Every clip is a function f(t) -> pose, with t in [0, 1). A pose maps bone
name -> (pitch, roll, twist) in degrees, in the bone's own local frame:

  pitch  about local X: + moves the bone tip toward the bone's local Z
         (forward for limbs/spine, up for feet/toes). Knees flex with -pitch,
         elbows flex with +pitch.
  roll   about local Z: + abducts (moves the limb away from the body).
  twist  about local Y (the bone axis): + turns left on the spine.

Roll and twist are mirrored automatically for Right* bones, so clips are
written once for the left side and the right side gets a phase offset.
"Hips@loc" is a (lateral, up, forward) offset in metres.

Locomotion phase: t = 0 is the left heel strike with the left leg forward.
All clips are in place (no root motion); the controller moves the body.
"""

import math

import bpy
from bpy_extras import anim_utils
from mathutils import Quaternion, Vector

TAU = math.tau
FPS = 30


def s(t, k=1.0, ph=0.0):
    return math.sin(TAU * (k * t + ph))


def c(t, k=1.0, ph=0.0):
    return math.cos(TAU * (k * t + ph))


def pos(x):
    return max(0.0, x)


def side_pose(pose, side, t, fn):
    """fn(t) -> dict of generic limb values; store as Left/Right bones."""
    pre = "Left" if side == "l" else "Right"
    for k, v in fn(t).items():
        pose[pre + k] = v


# ---------------------------------------------------------------------------
# Base stance
# ---------------------------------------------------------------------------
ARM_DOWN = -38.0  # roll that brings the A-pose arm down beside the body


def stance(pose, arm_roll=ARM_DOWN, elbow=10.0):
    for pre in ("Left", "Right"):
        pose.setdefault(pre + "UpperArm", (4.0, arm_roll, 0.0))
        pose.setdefault(pre + "LowerArm", (elbow, 0.0, 0.0))
        pose.setdefault(pre + "Hand", (0.0, 0.0, 0.0))
        pose.setdefault(pre + "UpperLeg", (0.0, 1.5, 0.0))
        pose.setdefault(pre + "LowerLeg", (-2.0, 0.0, 0.0))
        pose.setdefault(pre + "Foot", (0.0, 0.0, 0.0))
    return pose


# ---------------------------------------------------------------------------
# Clips
# ---------------------------------------------------------------------------


def idle(t):
    p = {}
    br = s(t)  # one breath per loop
    sway = s(t, 1, 0.25)
    p["Hips"] = (0.0, 1.2 * sway, 0.0)
    p["Hips@loc"] = (0.012 * sway, -0.004 * (1 - c(t)) * 0.5, 0.0)
    p["Spine"] = (-0.6 * br, -0.8 * sway, 0.0)
    p["Chest"] = (-1.0 * br, -0.4 * sway, 0.0)
    p["UpperChest"] = (-1.2 * br, 0.0, 0.0)
    p["Neck"] = (1.0 * br, 0.0, 2.0 * s(t, 1, 0.1))
    p["Head"] = (2.0, 0.0, 3.0 * s(t, 1, 0.3))
    for pre, sg in (("Left", 1), ("Right", -1)):
        p[pre + "UpperArm"] = (5.0 + 1.5 * br, ARM_DOWN - 1.5 + 1.2 * br, 4.0)
        p[pre + "LowerArm"] = (14.0 + 1.5 * br, 0.0, 0.0)
        p[pre + "Hand"] = (6.0, 0.0, 0.0)
        p[pre + "UpperLeg"] = (0.0, 3.0 - 1.0 * sway * sg, 2.0)
        p[pre + "LowerLeg"] = (-3.0 - 1.5 * pos(sway * sg), 0.0, 0.0)
        p[pre + "Foot"] = (1.0, 0.0, 0.0)
    return p


def locomotion(t, *, thigh_fwd, thigh_back, knee_swing, knee_stance, lean, bob, arm_swing, elbow, elbow_swing, hip_yaw, chest_yaw, foot_push, flight=0.0, arm_out=0.0):
    p = {}
    # body
    p["Hips"] = (lean * 0.5, 0.0, hip_yaw * c(t))
    p["Hips@loc"] = (0.0, -bob * c(t, 2) - (bob * 0.6 if flight else 0.0), 0.0)
    p["Spine"] = (lean * 0.3, 0.0, -hip_yaw * 0.4 * c(t))
    p["Chest"] = (lean * 0.2, 0.0, -chest_yaw * c(t))
    p["UpperChest"] = (lean * 0.1, 0.0, -chest_yaw * 0.4 * c(t))
    p["Neck"] = (-lean * 0.5, 0.0, chest_yaw * 0.6 * c(t))
    p["Head"] = (-lean * 0.4 + 2.0, 0.0, hip_yaw * 0.3 * c(t))
    for side, ph in (("Left", 0.0), ("Right", 0.5)):
        tt = (t + ph) % 1.0
        # thigh: forward at tt=0, back at tt=0.5
        mid = (thigh_fwd - thigh_back) * 0.5
        amp = (thigh_fwd + thigh_back) * 0.5
        thigh = mid + amp * c(tt)
        swing = pos(-s(tt))  # 0..1 during swing (tt in 0.5..1)
        stance_load = pos(s(tt, 2)) if tt < 0.5 else 0.0
        knee = -(knee_swing * swing ** 1.2 + knee_stance * stance_load + 3.0)
        # foot: keep roughly flat in stance, push off late stance, toes up at strike
        flat = -(thigh + knee)  # compensate leg angle (both measured as tip-forward)
        push = foot_push * pos(s(tt, 1, -0.1)) * (1 if tt > 0.3 else 0)
        foot = 0.6 * flat - push + 8.0 * pos(c(tt, 1)) * 0.5
        p[side + "UpperLeg"] = (thigh, 2.0, 0.0)
        p[side + "LowerLeg"] = (knee, 0.0, 0.0)
        p[side + "Foot"] = (foot, 0.0, 0.0)
        p[side + "Toes"] = (push * 0.4, 0.0, 0.0)
        # arms swing opposite to the same-side leg
        arm = -arm_swing * c(tt)
        el = elbow + elbow_swing * pos(-c(tt))
        p[side + "UpperArm"] = (arm + lean * 0.3, ARM_DOWN + arm_out, 0.0)
        p[side + "LowerArm"] = (el, 0.0, 0.0)
        p[side + "Hand"] = (5.0, 0.0, 0.0)
    return p


def walk(t):
    return locomotion(
        t, thigh_fwd=26, thigh_back=18, knee_swing=55, knee_stance=8, lean=3, bob=0.022,
        arm_swing=17, elbow=12, elbow_swing=10, hip_yaw=5, chest_yaw=4, foot_push=18,
    )


def run(t):
    return locomotion(
        t, thigh_fwd=42, thigh_back=24, knee_swing=95, knee_stance=18, lean=8, bob=0.03,
        arm_swing=32, elbow=70, elbow_swing=15, hip_yaw=7, chest_yaw=8, foot_push=28, flight=1, arm_out=4,
    )


def sprint(t):
    return locomotion(
        t, thigh_fwd=62, thigh_back=30, knee_swing=120, knee_stance=22, lean=15, bob=0.035,
        arm_swing=52, elbow=85, elbow_swing=10, hip_yaw=8, chest_yaw=10, foot_push=35, flight=1, arm_out=6,
    )


def jump(t):
    # takeoff -> tucked airborne pose (non-looping, 0.33 s)
    k = min(1.0, t * 1.25)
    e = k * k * (3 - 2 * k)
    p = {}
    p["Hips"] = (lerp(10, 4, e), 0.0, 0.0)
    p["Hips@loc"] = (0.0, lerp(-0.08, 0.02, e), 0.0)
    p["Spine"] = (lerp(8, 2, e), 0.0, 0.0)
    p["Chest"] = (lerp(4, -2, e), 0.0, 0.0)
    p["Head"] = (-4.0, 0.0, 0.0)
    p["LeftUpperLeg"] = (lerp(30, 55, e), 3.0, 0.0)
    p["LeftLowerLeg"] = (lerp(-50, -85, e), 0.0, 0.0)
    p["LeftFoot"] = (lerp(10, 25, e), 0.0, 0.0)
    p["RightUpperLeg"] = (lerp(20, -5, e), 3.0, 0.0)
    p["RightLowerLeg"] = (lerp(-40, -35, e), 0.0, 0.0)
    p["RightFoot"] = (lerp(10, -15, e), 0.0, 0.0)
    for pre, ph in (("Left", -1), ("Right", 1)):
        p[pre + "UpperArm"] = (lerp(-10, 45 * ph * -1 + 10, e), lerp(ARM_DOWN, ARM_DOWN + 30, e), 0.0)
        p[pre + "LowerArm"] = (lerp(30, 45, e), 0.0, 0.0)
    return p


def fall(t):
    w = s(t)
    p = {}
    p["Hips"] = (4.0, 0.0, 2.0 * w)
    p["Spine"] = (2.0, 0.0, 0.0)
    p["Chest"] = (-3.0, 0.0, -2.0 * w)
    p["Head"] = (-6.0, 0.0, 0.0)
    p["LeftUpperLeg"] = (35 + 6 * w, 4.0, 0.0)
    p["LeftLowerLeg"] = (-60 - 8 * w, 0.0, 0.0)
    p["RightUpperLeg"] = (5 - 6 * w, 4.0, 0.0)
    p["RightLowerLeg"] = (-35 + 8 * w, 0.0, 0.0)
    p["LeftFoot"] = (15.0, 0.0, 0.0)
    p["RightFoot"] = (5.0, 0.0, 0.0)
    for pre, sg in (("Left", 1), ("Right", -1)):
        p[pre + "UpperArm"] = (10 + 12 * w * sg, ARM_DOWN + 42 + 6 * s(t, 2), 0.0)
        p[pre + "LowerArm"] = (35 + 10 * w * sg, 0.0, 0.0)
        p[pre + "Hand"] = (10.0, 0.0, 0.0)
    return p


def land(t):
    # crouch on impact, rise back to stance (non-looping, 0.4 s)
    k = math.sin(math.pi * min(1.0, t * 1.1)) if t < 0.9 else 0.0
    d = k * (1.0 - 0.3 * t)
    p = {}
    p["Hips"] = (14 * d, 0.0, 0.0)
    p["Hips@loc"] = (0.0, -0.17 * d, 0.0)
    p["Spine"] = (8 * d, 0.0, 0.0)
    p["Chest"] = (4 * d, 0.0, 0.0)
    p["Head"] = (-10 * d, 0.0, 0.0)
    for pre in ("Left", "Right"):
        p[pre + "UpperLeg"] = (38 * d, 3.0, 0.0)
        p[pre + "LowerLeg"] = (-70 * d - 2, 0.0, 0.0)
        p[pre + "Foot"] = (32 * d - 14 * d, 0.0, 0.0)
        p[pre + "UpperArm"] = (18 * d + 4, ARM_DOWN + 14 * d, 0.0)
        p[pre + "LowerArm"] = (25 * d + 12, 0.0, 0.0)
    return p


def swim_idle(t):
    # treading water: upright, legs cycling, arms sculling
    p = {}
    p["Hips"] = (12.0, 0.0, 0.0)
    p["Hips@loc"] = (0.0, 0.03 * s(t, 2), 0.0)
    p["Spine"] = (-4.0, 0.0, 0.0)
    p["Chest"] = (-4.0, 0.0, 3.0 * s(t))
    p["Neck"] = (-6.0, 0.0, 0.0)
    p["Head"] = (-4.0, 0.0, 0.0)
    for side, ph in (("Left", 0.0), ("Right", 0.5)):
        tt = (t + ph) % 1.0
        p[side + "UpperLeg"] = (25 + 25 * s(tt), 8.0, 0.0)
        p[side + "LowerLeg"] = (-55 - 25 * c(tt), 0.0, 0.0)
        p[side + "Foot"] = (-20.0 + 15 * s(tt), 0.0, 0.0)
    for side in ("Left", "Right"):
        sc = s(t, 2)
        p[side + "UpperArm"] = (22.0, ARM_DOWN + 30 + 6 * sc, 0.0)
        p[side + "LowerArm"] = (45.0, 0.0, 25.0 * sc)
        p[side + "Hand"] = (0.0, 0.0, 30.0 * sc)
    return p


def swim(t):
    # head-up front crawl: body near horizontal, alternating arm windmill, flutter kick
    p = {}
    p["Hips"] = (72.0, 0.0, 6.0 * s(t))
    p["Hips@loc"] = (0.0, 0.0, 0.0)
    p["Spine"] = (4.0, 0.0, -4.0 * s(t))
    p["Chest"] = (0.0, 0.0, -8.0 * s(t))
    p["UpperChest"] = (-6.0, 0.0, 0.0)
    p["Neck"] = (-30.0, 0.0, 8.0 * s(t))
    p["Head"] = (-28.0, 0.0, 0.0)
    for side, ph in (("Left", 0.0), ("Right", 0.5)):
        tt = (t + ph) % 1.0
        # full circle. pitch 0 = arm along the body toward the feet, -90 = up
        # out of the water (recovery), -180 = reaching ahead, -270 (= +90) =
        # pulling down through the water, back to the hips.
        ang = -360.0 * tt
        p[side + "UpperArm"] = (ang, ARM_DOWN + 10, 0.0)
        p[side + "LowerArm"] = (25.0 + 25.0 * pos(s(tt)), 0.0, 0.0)
        p[side + "Hand"] = (10.0, 0.0, 0.0)
        kick = s(tt, 2)
        p[side + "UpperLeg"] = (-6 + 14 * kick, 3.0, 0.0)
        p[side + "LowerLeg"] = (-12 - 14 * pos(kick), 0.0, 0.0)
        p[side + "Foot"] = (-35.0, 0.0, 0.0)
    return p


def lerp(a, b, t):
    return a + (b - a) * t


# name -> (function, frames, loop)
CLIPS = {
    "idle": (idle, 72, True),
    "walk": (walk, 32, True),
    "run": (run, 22, True),
    "sprint": (sprint, 17, True),
    "jump": (jump, 10, False),
    "fall": (fall, 24, True),
    "land": (land, 12, False),
    "swim_idle": (swim_idle, 48, True),
    "swim": (swim, 40, True),
}

# Nominal ground speed each locomotion clip was authored for (m/s); the game
# reads the same numbers from data/characters/*.tres to scale playback.
NOMINAL_SPEED = {"walk": 1.6, "run": 4.2, "sprint": 7.0, "swim": 1.4}


# ---------------------------------------------------------------------------
# Keyframing
# ---------------------------------------------------------------------------


def _local_quat(pitch, roll, twist, mirror):
    if mirror:
        roll, twist = -roll, -twist
    qz = Quaternion((0, 0, 1), math.radians(roll))
    qx = Quaternion((1, 0, 0), math.radians(pitch))
    qy = Quaternion((0, 1, 0), math.radians(twist))
    return qz @ qx @ qy


def bake_clip(arm, name, fn, frames, loop, step=1):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    pbones = arm.pose.bones
    for pb in pbones:
        pb.rotation_mode = "QUATERNION"
    keys = list(range(0, frames + 1, step))
    if keys[-1] != frames:
        keys.append(frames)
    for f in keys:
        t = (f / frames) % 1.0 if loop else min(1.0, f / frames)
        pose = stance(fn(t))
        for pb in pbones:
            if pb.name == "Root":
                continue
            pr = pose.get(pb.name, (0.0, 0.0, 0.0))
            pb.rotation_quaternion = _local_quat(*pr, mirror=pb.name.startswith("Right"))
            pb.keyframe_insert("rotation_quaternion", frame=f)
        hips = pbones["Hips"]
        lx, up, fwd = pose.get("Hips@loc", (0.0, 0.0, 0.0))
        # Hips local axes: X lateral (+X world), Y up (bone axis), Z forward
        hips.location = Vector((lx, up, fwd))
        hips.keyframe_insert("location", frame=f)
    act.use_frame_range = True
    act.frame_start = 0
    act.frame_end = frames
    act.use_cyclic = loop
    cb = anim_utils.action_get_channelbag_for_slot(act, arm.animation_data.action_slot)
    for fc in cb.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
        if loop:
            fc.modifiers.new("CYCLES")
        fc.update()
    # reset pose for the next clip
    for pb in pbones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    return act


def bake_all(arm, clips=None):
    clips = clips or CLIPS
    acts = []
    for name, (fn, frames, loop) in clips.items():
        acts.append(bake_clip(arm, name, fn, frames, loop))
    arm.animation_data.action = None
    return acts
