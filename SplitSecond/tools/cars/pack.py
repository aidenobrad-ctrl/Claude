"""Builds SPLIT SECOND's cars in Blender (as the `bpy` module) and packs each into a GLB made
for a phone: the whole body is one mesh with one material, and every vertex carries

  UV.x   material id (see MATS; the shader looks finishes up by it), as (id + 0.5) / 32
  UV.y   baked ambient occlusion
  UV2    0 on the body; on wheel vertices that spin, the offset from the hub (y, z), so
         the shader can turn the wheels without a node or draw call per wheel

  python pack.py --out ../../assets/cars --meta ../../scripts/car_meta.gd [--cars a,b]

Player cars keep their wheels as separate nodes (suspension and steering move them).
Godot frame: Y up, the car faces -Z, origin on the ground at the middle of the wheelbase.
"""
import argparse
import json
import math
import os
import struct
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_car as B  # noqa: E402
import roster  # noqa: E402
from halcyon.cars import CARS  # noqa: E402

MATS = ['Paint', 'Accent', 'Glass', 'Trim', 'Gloss', 'Chrome', 'Grille', 'Gap', 'Cladding', 'Carbon',
        'LightFront', 'DRL', 'LightRear', 'LightRearBar', 'Plate', 'Rubber', 'Rim', 'Brake', 'Caliper',
        'Dark', 'Interior', 'Fabric', 'Mirror', 'Cargo', 'Signal', 'Under']
MID = {n: i for i, n in enumerate(MATS)}
SKIP = ('Cabin', 'Seats', 'SteeringWheel', 'Wiper', 'RearWiper')
WHEELS = ('FL', 'FR', 'RL', 'RR')


def to_godot(a):
    return np.stack([-a[:, 0], a[:, 2], a[:, 1]], axis=1)


def read(ob):
    """Triangle soup of an object in Godot space: (positions, normals, material ids), per corner."""
    me = ob.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    if n == 0:
        return None
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    tv = np.empty(n * 3, dtype=np.int64); me.loop_triangles.foreach_get('vertices', tv)
    tl = np.empty(n * 3, dtype=np.int64); me.loop_triangles.foreach_get('loops', tl)
    mi = np.empty(n, dtype=np.int64); me.loop_triangles.foreach_get('material_index', mi)
    cn = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get('vector', cn); cn = cn.reshape(-1, 3)
    m = np.array(ob.matrix_world)
    p = co[tv] @ m[:3, :3].T + m[:3, 3]
    nn = cn[tl] @ m[:3, :3].T
    names = [s.material.name.replace('Halcyon_', '').split('.')[0] if s.material else 'Trim' for s in ob.material_slots]
    ids = np.array([MID.get(x, MID['Trim']) for x in names] or [MID['Trim']])[np.minimum(mi, max(len(names) - 1, 0))]
    return to_godot(p), to_godot(nn), np.repeat(ids, 3)


def box(lo, hi, mat, bevel=0.0):
    lo, hi = np.array(lo, float), np.array(hi, float)
    P, N = [], []
    for ax in range(3):
        for sgn in (-1, 1):
            a, b = (ax + 1) % 3, (ax + 2) % 3
            c = np.zeros((4, 3))
            c[:, ax] = hi[ax] if sgn > 0 else lo[ax]
            c[:, a] = [lo[a], hi[a], hi[a], lo[a]]
            c[:, b] = [lo[b], lo[b], hi[b], hi[b]]
            if sgn < 0:
                c = c[::-1]
            n = np.zeros(3); n[ax] = sgn
            P.append(c[[0, 1, 2, 0, 2, 3]]); N.append(np.tile(n, (6, 1)))
    P, N = np.concatenate(P), np.concatenate(N)
    return P, N, np.full(len(P), MID[mat])


def ao(P, N, occ, rays=28, reach=1.3):
    """Hemisphere ambient occlusion at each vertex, against the car itself and the ground."""
    tree = BVHTree.FromPolygons([Vector(p) for p in occ], [(i, i + 1, i + 2) for i in range(0, len(occ), 3)])
    k = np.arange(rays) + 0.5
    r, phi = np.sqrt(k / rays), k * math.pi * (3 - math.sqrt(5))
    local = np.stack([r * np.cos(phi), r * np.sin(phi), np.sqrt(np.maximum(1 - k / rays, 0))], axis=1)
    out = np.empty(len(P))
    for i in range(len(P)):
        n = N[i]
        t = np.cross(n, [0.0, 1.0, 0.0] if abs(n[1]) < 0.9 else [1.0, 0.0, 0.0]); t /= np.linalg.norm(t)
        D = local[:, :1] * t + local[:, 1:2] * np.cross(n, t) + local[:, 2:] * n
        o = Vector(P[i] + n * 0.006)
        s = 0.0
        for d in D:
            hit = tree.ray_cast(o, Vector(d), reach)
            if hit[0] is not None:
                s += 1.0 - 0.75 * (hit[3] / reach)
            elif d[1] < -0.05 and -o[1] / d[1] < reach * 0.6:
                s += 0.55
        out[i] = 1.0 - s / rays
    return np.clip(out, 0.0, 1.0)


def weld(P, N, ids, spin):
    key = np.concatenate([np.round(P * 5000), np.round(N * 200), ids[:, None], np.round(spin * 5000)], axis=1).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return P[first], N[first], ids[first], spin[first], inv.reshape(-1)


class Glb:
    def __init__(self):
        self.bin = bytearray(); self.j = {'asset': {'version': '2.0', 'generator': 'split-second pack.py'}, 'scene': 0,
                                          'scenes': [{'nodes': []}], 'nodes': [], 'meshes': [], 'accessors': [],
                                          'bufferViews': [], 'materials': [{'name': 'Car'}]}

    def acc(self, a, ctype, kind, target, minmax=False):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j['bufferViews'].append({'buffer': 0, 'byteOffset': len(self.bin), 'byteLength': a.nbytes, 'target': target})
        self.bin += a.tobytes()
        d = {'bufferView': len(self.j['bufferViews']) - 1, 'componentType': ctype, 'count': len(a), 'type': kind}
        if minmax:
            d['min'], d['max'] = a.min(0).tolist(), a.max(0).tolist()
        self.j['accessors'].append(d)
        return len(self.j['accessors']) - 1

    def add(self, name, P, N, uv, uv2, idx, pos=(0, 0, 0)):
        at = {'POSITION': self.acc(P.astype('<f4'), 5126, 'VEC3', 34962, True), 'NORMAL': self.acc(N.astype('<f4'), 5126, 'VEC3', 34962),
              'TEXCOORD_0': self.acc(uv.astype('<f4'), 5126, 'VEC2', 34962), 'TEXCOORD_1': self.acc(uv2.astype('<f4'), 5126, 'VEC2', 34962)}
        i = self.acc(idx.astype('<u2') if len(P) < 65535 else idx.astype('<u4'), 5123 if len(P) < 65535 else 5125, 'SCALAR', 34963)
        self.j['meshes'].append({'name': name, 'primitives': [{'attributes': at, 'indices': i, 'material': 0}]})
        self.j['nodes'].append({'name': name, 'mesh': len(self.j['meshes']) - 1, 'translation': [float(x) for x in pos]})
        self.j['scenes'][0]['nodes'].append(len(self.j['nodes']) - 1)

    def write(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j['buffers'] = [{'byteLength': len(self.bin)}]
        js = json.dumps(self.j, separators=(',', ':')).encode()
        js += b' ' * (-len(js) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(self.bin)))
            f.write(struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(self.bin), 0x004E4942) + self.bin)


def centroid(P, sel):
    q = P[sel]
    return None if len(q) == 0 else [round(float(x), 3) for x in ((q.min(0) + q.max(0)) / 2)]


def pack(car, out):
    player = car in roster.PLAYER
    lod = 0 if player else 2
    B.BODY_TRIS = (11000, 6000, 2600)
    B.INSERT_EDGE = (0.06, 0.10, 0.17)
    B.PATCH_EDGE = (0.018, 0.035, 0.06)
    B.reset_scene()
    B.build(car, 0.012 if player else 0.015)
    spec, sh = CARS[car], CARS[car]['shape']
    bpy.context.view_layer.update()
    body, wheels, hubs = [], {k: [] for k in WHEELS}, {}
    for ob in bpy.context.scene.objects:
        if ob.type == 'EMPTY' and ob.name.startswith('Wheel_'):
            hubs[ob.name[6:8]] = to_godot(np.array([ob.matrix_world.translation]))[0]
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH' or ob.name.startswith(SKIP):
            continue
        k = ob.name.rfind('_LOD')
        want = lod
        if ob.name.startswith('Wheel_'):
            want = 0 if player else (2 if car != 'stallworth-courier' else 2)
            want = 1 if player else want
        if k >= 0 and ob.name[k + 4:] != str(want):
            continue
        m = read(ob)
        if m is None:
            continue
        key = ob.name.split('_')[1][:2] if ob.name.startswith(('Wheel_', 'Caliper_')) else None
        if key:
            if ob.name.startswith('Caliper_') and not player:
                continue
            spin = (m[0] - hubs[key])[:, 1:3] if ob.name.startswith('Wheel_') else np.zeros((len(m[0]), 2))
            wheels[key].append((*m, spin))
        else:
            body.append((*m, np.zeros((len(m[0]), 2))))
    u2z = lambda u: -(u - (sh.axle_f + sh.axle_r) / 2)
    if 'cargo_box' in spec:
        c = spec['cargo_box']
        z0 = u2z(sh.u_rear + 0.06 + sh.bed_len - 0.10); z1 = u2z(sh.u_rear) + 0.03
        for b in (box((-c['half'], c['z0'], z0), (c['half'], c['z1'], z1), 'Cargo'),
                  box((-c['half'] - 0.02, c['z0'] - 0.09, z0 - 0.02), (c['half'] + 0.02, c['z0'] + 0.03, z1 + 0.02), 'Cladding'),
                  box((-c['half'] - 0.015, c['z1'] - 0.07, z0 - 0.015), (c['half'] + 0.015, c['z1'] + 0.015, z1 + 0.015), 'Chrome'),
                  box((-c['half'] + 0.10, c['z0'] + 0.14, z1), (-0.03, c['z1'] - 0.16, z1 + 0.03), 'Cargo'),
                  box((0.03, c['z0'] + 0.14, z1), (c['half'] - 0.10, c['z1'] - 0.16, z1 + 0.03), 'Cargo'),
                  box((-c['half'] + 0.04, c['z0'] - 0.26, z1 - 0.10), (c['half'] - 0.04, c['z0'] - 0.09, z1 + 0.03), 'Trim'),
                  box((-c['half'] + 0.08, c['z0'] - 0.235, z1 + 0.03), (-c['half'] + 0.42, c['z0'] - 0.115, z1 + 0.05), 'LightRear'),
                  box((c['half'] - 0.42, c['z0'] - 0.235, z1 + 0.03), (c['half'] - 0.08, c['z0'] - 0.115, z1 + 0.05), 'LightRear'),
                  box((-0.95, c['z1'] - 0.055, z1 + 0.015), (-0.75, c['z1'] - 0.015, z1 + 0.03), 'LightRear'),
                  box((0.75, c['z1'] - 0.055, z1 + 0.015), (0.95, c['z1'] - 0.015, z1 + 0.03), 'LightRear')):
            body.append((*b, np.zeros((len(b[0]), 2))))
        body = [tuple(a[np.repeat(~drop, 3)] for a in p) if (drop := _bed_faces(p, z0, z1, c)).any() else p for p in body]
    cat = lambda parts: [np.concatenate([p[i] for p in parts]) for i in range(4)]
    occ = np.concatenate([p[0] for p in body] + [p[0] for k in WHEELS for p in wheels[k]])
    g = Glb()
    tris = 0

    def emit(name, parts, pos=(0, 0, 0)):
        nonlocal tris
        P, N, ids, spin, idx = weld(*cat(parts))
        N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        occl = ao(P, N, occ)
        uv = np.stack([(ids + 0.5) / 32.0, occl], axis=1)
        tris += len(idx) // 3
        g.add(name, P - np.array(pos), N, uv, spin, idx, pos)
        return P, ids

    if player:
        P, ids = emit('Body', body)
        for k in WHEELS:
            emit('Wheel_' + k, wheels[k], hubs[k])
    else:
        P, ids = emit('Body', body + [w for k in WHEELS for w in wheels[k]])
    path = os.path.join(out, car + '.glb')
    g.write(path)
    front = np.isin(ids, [MID['LightFront'], MID['DRL']]) & (P[:, 2] < 0)
    rear = np.isin(ids, [MID['LightRear'], MID['LightRearBar']]) & (P[:, 2] > 0) & (P[:, 1] < 2.4)
    half = lambda sel: centroid(P, sel & (P[:, 0] > 0.12)) or centroid(P, sel)
    meta = {
        'name': spec['name'], 'length': round(float(P[:, 2].max() - P[:, 2].min()), 3), 'width': sh.width if 'cargo_box' not in spec else 2.4,
        'height': round(float(P[:, 1].max()), 3), 'z_front': round(float(P[:, 2].min()), 3), 'z_rear': round(float(P[:, 2].max()), 3),
        'wheelbase': sh.wheelbase, 'track_f': sh.track_f, 'track_r': sh.track_r, 'wheel_r': sh.tire_r,
        'hood_y': round(sh.cowl_z, 3), 'cowl_z': round(u2z(sh.cowl_u), 3), 'clearance': sh.clearance,
        'head': half(front), 'tail': half(rear), 'exhausts': spec.get('exhausts', 0),
        'exhaust_x': [round(float(abs(v)), 3) for v in spec.get('exhaust_vs', [spec.get('exhaust_v', 0.5)])],
        'paint': '%06x' % spec['paint'], 'accent': '%06x' % spec.get('accent', 0x111111), 'rim': '%06x' % spec.get('rim', 0x9A9FA6),
        'caliper': '%06x' % spec.get('caliper', 0xD92B1C), 'tris': tris,
    }
    print(f"@@ {car}: {tris} tris, {os.path.getsize(path) // 1024} KB, head {meta['head']} tail {meta['tail']}", flush=True)
    return meta


def _bed_faces(p, z0, z1, c):
    """Triangles of the pickup bed hidden inside the cargo box."""
    P = p[0].reshape(-1, 3, 3)
    return ((P[:, :, 2] > z0 + 0.02) & (P[:, :, 2] < z1 - 0.01) & (P[:, :, 1] > c['z0'] + 0.03)).all(axis=1)


def main():
    a = argparse.ArgumentParser()
    a.add_argument('--out', required=True)
    a.add_argument('--meta', default='')
    a.add_argument('--cars', default=','.join(roster.PLAYER + roster.TRAFFIC))
    a = a.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for car in a.cars.split(','):
        m = pack(car, a.out)
        with open(os.path.join(a.out, car + '.meta.json'), 'w') as f:
            json.dump(m, f, sort_keys=True)
    if a.meta:
        write_meta(a.out, a.meta)


def write_meta(out, path):
    rows = {}
    for car in roster.PLAYER + roster.TRAFFIC:
        p = os.path.join(out, car + '.meta.json')
        if os.path.exists(p):
            rows[car] = json.load(open(p))
    with open(path, 'w') as f:
        f.write('class_name CarMeta\n## Generated by tools/cars/pack.py: dimensions and lamp positions measured from the models.\n\nconst CARS := {\n')
        for car, m in rows.items():
            f.write(f'\t"{car}": {json.dumps(m)},\n')
        f.write('}\n')


if __name__ == '__main__':
    main()
