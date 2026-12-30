class_name RoadMesh
## Builds the straight 80 m stretch that Road bends, for each place and number of lanes, and what
## stands over it now and then: sign gantries, bridge towers, tunnel arches.

const L := 80.0

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, id: float, extra := 0.0, seed_x := 0.0) -> void:
	var nn := (c - a).cross(b - a).normalized()
	var k := v.size()
	v.append_array([a, b, c, d])
	for _i in 4:
		n.append(nn)
		uv.append(Vector2(seed_x, 0.0))
		uv2.append(Vector2(id, extra))
	idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])


func box(lo: Vector3, hi: Vector3, id: float, extra := 0.0, seed_x := 0.0) -> void:
	var p: Array[Vector3] = []
	for i in 8:
		p.append(Vector3(hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z))
	quad(p[4], p[6], p[7], p[5], id, extra, seed_x)
	quad(p[1], p[3], p[2], p[0], id, extra, seed_x)
	quad(p[0], p[2], p[6], p[4], id, extra, seed_x)
	quad(p[5], p[7], p[3], p[1], id, extra, seed_x)
	quad(p[2], p[3], p[7], p[6], id, extra, seed_x)


func beam(a: Vector3, b: Vector3, r: float, id: float) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var y := d.cross(x).normalized() * r
	var ring := [x + y, y - x, -x - y, x - y]
	for i in 4:
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[(i + 1) % 4]
		quad(a + p, b + p, b + q, a + q, id)


## A profile (u, height) extruded along the stretch.
func rail(profile: Array[Vector2], id: float, segs: int, flip := false) -> void:
	for i in segs:
		var z0 := -L * i / segs
		var z1 := -L * (i + 1) / segs
		for j in profile.size() - 1:
			var a := profile[j]
			var b := profile[j + 1]
			if flip:
				quad(Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1), Vector3(a.x, a.y, z0), id)
			else:
				quad(Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0), id)


## Jersey barrier: the classic safety shape, centred at u.
func jersey(u: float, h := 0.95) -> void:
	var p: Array[Vector2] = [
		Vector2(u - 0.34, 0.0), Vector2(u - 0.34, 0.08), Vector2(u - 0.17, 0.33), Vector2(u - 0.10, h),
		Vector2(u + 0.10, h), Vector2(u + 0.17, 0.33), Vector2(u + 0.34, 0.08), Vector2(u + 0.34, 0.0),
	]
	rail(p, 0.0, 10)


func lamp(post_u: float, head_u: float, s: float) -> void:
	var z := -s
	var up := Vector3(post_u, 9.3, z)
	beam(Vector3(post_u, 0.0, z), up, 0.09, 1.0)
	beam(up, Vector3(head_u, 9.75, z), 0.055, 1.0)
	var o := Vector3(head_u, 9.72, z)
	box(o + Vector3(-0.65, -0.02, -0.17), o + Vector3(0.65, 0.10, 0.17), 1.0)
	quad(o + Vector3(-0.55, -0.04, -0.13), o + Vector3(0.55, -0.04, -0.13), o + Vector3(0.55, -0.04, 0.13), o + Vector3(-0.55, -0.04, 0.13), 2.0)


func commit(mesh: ArrayMesh, with_col := false) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	if with_col:
		a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)


func sprite(centre: Vector3, kind: float, extra := 0.0, seed_r := 0.0) -> void:
	var k := v.size()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		v.append(centre)
		n.append(Vector3.UP)
		uv.append(c)
		uv2.append(Vector2(kind, extra))
		col.append(Color(seed_r, 0, 0))
	idx.append_array([k, k + 2, k + 1, k, k + 3, k + 2])


## half: half the width of our lanes. Everything else hangs off that: the median wall is centred
## 1.6 m left of them, the outer wall 2.6 m right, and the far carriageway mirrors ours.
static func stretch(place: int, half: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var mid := -(half + 1.6)
	var far := mid * 2.0             # mirrors u about the median: far - u
	var outer := half + 2.6
	# Surface 0: asphalt, both carriageways.
	var m := RoadMesh.new()
	var from := far - outer - 0.2
	var cols: Array[float] = [from, lerpf(from, mid, 0.25), lerpf(from, mid, 0.5), lerpf(from, mid, 0.75), mid,
		-half * 0.6, 0.0, half * 0.6, outer + 0.2]
	var rows := 16
	for i in rows + 1:
		for u in cols:
			m.v.append(Vector3(u, 0.0, -L * i / rows))
			m.n.append(Vector3.UP)
			m.uv.append(Vector2.ZERO)
			m.uv2.append(Vector2.ZERO)
	var w := cols.size()
	for i in rows:
		for j in w - 1:
			var a := i * w + j
			m.idx.append_array([a, a + w, a + w + 1, a, a + w + 1, a + 1])
	m.commit(mesh)
	# Surface 1: barriers, lamps, reflectors, light strips, oncoming cars.
	m = RoadMesh.new()
	m.jersey(mid)
	m.jersey(outer)
	m.jersey(far - outer)
	m.rail([Vector2(outer - 0.13, 0.90), Vector2(outer - 0.13, 0.955), Vector2(outer - 0.05, 0.965)] as Array[Vector2], 4.0, 10)
	m.rail([Vector2(far - outer + 0.05, 0.965), Vector2(far - outer + 0.13, 0.955), Vector2(far - outer + 0.13, 0.90)] as Array[Vector2], 4.0, 10)
	for i in 8:
		var s := 5.0 + 10.0 * i
		m.box(Vector3(outer - 0.22, 0.55, -s - 0.05), Vector3(outer - 0.18, 0.65, -s + 0.05), 3.0)
		m.box(Vector3(mid + 0.18, 0.55, -s - 0.05), Vector3(mid + 0.22, 0.65, -s + 0.05), 3.0)
	if place != Places.TUNNEL:
		# A handrail over the outer wall.
		m.rail([Vector2(outer + 0.06, 1.25), Vector2(outer, 1.31), Vector2(outer - 0.06, 1.25), Vector2(outer, 1.19), Vector2(outer + 0.06, 1.25)] as Array[Vector2], 1.0, 10)
		for i in 16:
			var s := 2.5 + 5.0 * i
			m.box(Vector3(outer - 0.03, 0.9, -s - 0.03), Vector3(outer + 0.03, 1.25, -s + 0.03), 1.0)
	# The two rows of lamps: their places must match lamp_light() in night.gdshaderinc.
	var heads: Array[Vector2] = []    # u, s
	var gap := (Places.ALL[place]["lamp"] as Vector3).y
	var n_lamps := int(L / gap)
	for i in n_lamps:
		for u: float in [half - 0.6, far - half + 0.6]:
			heads.append(Vector2(u, gap * i))
		for u: float in [1.6 - half, far - 1.6 + half]:
			heads.append(Vector2(u, gap * (i + 0.5)))
	match place:
		Places.TUNNEL:
			_tunnel(m, mid, outer, far, heads)
		_:
			for h in heads:
				var post := mid
				if is_equal_approx(h.x, half - 0.6):
					post = outer + 0.5
				elif is_equal_approx(h.x, far - half + 0.6):
					post = far - outer - 0.5
				m.lamp(post, h.x, h.y)
	if place == Places.BRIDGE:
		_cables(m, outer + 1.1)
		_cables(m, far - outer - 1.1)
	for i in 3:
		var z0 := 8.0 + 26.6 * i
		var r := 0.13 + 0.31 * i
		m.box(Vector3(-0.88, 0.25, -2.2), Vector3(0.88, 0.95, 2.2), 5.0, z0, r)
		m.box(Vector3(-0.68, 0.95, -0.9), Vector3(0.68, 1.42, 1.3), 5.0, z0, r)
	m.commit(mesh)
	# Surface 2: halos and light shafts.
	m = RoadMesh.new()
	for h in heads:
		if place == Places.TUNNEL:
			m.sprite(Vector3(h.x, 5.95, -h.y), 0.0)
		else:
			m.sprite(Vector3(h.x, 9.62, -h.y), 0.0)
			m.sprite(Vector3(h.x, 9.62, -h.y), 1.0)
	if place == Places.BRIDGE:
		for u: float in [outer + 1.1, far - outer - 1.1]:
			for i in 8:
				m.sprite(Vector3(u, 0.35, -5.0 - 10.0 * i), 4.0)
	for i in 3:
		var z0 := 8.0 + 26.6 * i
		var r := 0.13 + 0.31 * i
		for x: float in [-0.65, 0.65]:
			m.sprite(Vector3(x, 0.66, 2.3), 2.0, z0, r)
			m.sprite(Vector3(x, 0.03, 2.4), 3.0, z0, r)
	m.commit(mesh, true)
	return mesh


## The main cable and its hangers. The shader lifts each point to the cable's height there.
static func _cables(m: RoadMesh, u: float) -> void:
	var r := 0.17
	for i in 10:
		var z0 := -L * i / 10.0
		var z1 := -L * (i + 1) / 10.0
		for q: Array in [[Vector2(-r, 0), Vector2(0, r)], [Vector2(0, r), Vector2(r, 0)], [Vector2(r, 0), Vector2(0, -r)], [Vector2(0, -r), Vector2(-r, 0)]]:
			var a: Vector2 = q[0]
			var b: Vector2 = q[1]
			m.quad(Vector3(u + a.x, a.y, z0), Vector3(u + a.x, a.y, z1), Vector3(u + b.x, b.y, z1), Vector3(u + b.x, b.y, z0), 8.0, 1.0)
	for i in 8:
		var z := -5.0 - 10.0 * i
		for d: Vector2 in [Vector2(0.05, 0.0), Vector2(0.0, 0.05)]:
			var k := m.v.size()
			m.v.append_array([Vector3(u - d.x, 0.2, z - d.y), Vector3(u + d.x, 0.2, z + d.y), Vector3(u + d.x, 0.0, z + d.y), Vector3(u - d.x, 0.0, z - d.y)])
			for c in 4:
				m.n.append(Vector3(d.y, 0, d.x).normalized())
				m.uv.append(Vector2.ZERO)
				m.uv2.append(Vector2(8.0, 0.0 if c < 2 else 1.0))
			m.idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])


## Walls, a roof, columns down the middle, and lights set into the ceiling.
static func _tunnel(m: RoadMesh, mid: float, outer: float, far: float, heads: Array[Vector2]) -> void:
	var wall := outer + 0.36
	var shell: Array[Vector2] = [Vector2(far - wall, 0.0), Vector2(far - wall, 4.7), Vector2(far - wall + 1.5, 6.3),
		Vector2(wall - 1.5, 6.3), Vector2(wall, 4.7), Vector2(wall, 0.0)]
	m.rail(shell, 6.0, 10)
	# A blue line of light runs along both walls.
	m.rail([Vector2(wall - 0.03, 3.56), Vector2(wall - 0.03, 3.68)] as Array[Vector2], 4.0, 10, true)
	m.rail([Vector2(far - wall + 0.03, 3.56), Vector2(far - wall + 0.03, 3.68)] as Array[Vector2], 4.0, 10)
	for i in 8:
		var s := 5.0 + 10.0 * i
		m.box(Vector3(mid - 0.22, 0.9, -s - 0.35), Vector3(mid + 0.22, 6.3, -s + 0.35), 0.0)
	m.box(Vector3(mid - 0.45, 5.7, -L), Vector3(mid + 0.45, 6.3, 0.0), 0.0)
	for h in heads:
		var o := Vector3(h.x, 6.12, -h.y)
		m.box(o + Vector3(-0.26, 0.0, -1.35), o + Vector3(0.26, 0.18, 1.35), 1.0)
		m.quad(o + Vector3(-0.19, -0.02, -1.25), o + Vector3(0.19, -0.02, -1.25), o + Vector3(0.19, -0.02, 1.25), o + Vector3(-0.19, -0.02, 1.25), 2.0)
	# Jet fans, in pairs under the roof.
	for u: float in [-1.4, 1.4]:
		for off: float in [0.5, far - 0.5]:
			m.beam(Vector3(off + u, 5.45, -38.0), Vector3(off + u, 5.45, -42.0), 0.36, 1.0)
			m.beam(Vector3(off + u, 5.7, -40.0), Vector3(off + u, 6.3, -40.0), 0.05, 1.0)


static func _props() -> ShaderMaterial:
	var props := ShaderMaterial.new()
	props.shader = load("res://shaders/props.gdshader")
	props.set_shader_parameter("noise", load("res://assets/tex/asphalt.png"))
	return props


## What stands over the road every few stretches.
static func landmark(place: int, half: float) -> ArrayMesh:
	match place:
		Places.BRIDGE: return _tower(half)
		Places.TUNNEL: return _arch(half)
		_: return _gantry(half, place)


## A bridge tower: two tapering legs either side of the whole deck, tied by cross-beams.
static func _tower(half: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var m := RoadMesh.new()
	var right := half + 5.2
	var left := -(half + 1.6) * 2.0 - right
	for u: float in [left, right]:
		var out := signf(u - left - 1.0)
		var y0 := -46.0
		for step: Array in [[-46.0, 14.0, 1.7, 2.6], [14.0, 36.0, 1.45, 2.2], [36.0, 57.0, 1.2, 1.8]]:
			m.box(Vector3(u - step[2], step[0], -step[3]), Vector3(u + step[2], step[1], step[3]), 7.0)
		m.box(Vector3(u - 0.25, 57.0, -0.25), Vector3(u + 0.25, 58.6, 0.25), 9.0)
	for y: Array in [[-6.0, 3.2], [15.0, 3.0], [34.5, 2.6], [53.0, 2.6]]:
		m.box(Vector3(left, y[0], -1.5), Vector3(right, y[0] + y[1], 1.5), 7.0)
	# The two diagonals high up give it a face.
	m.beam(Vector3(left, 37.0, 0), Vector3(right, 53.0, 0), 0.55, 7.0)
	m.beam(Vector3(right, 37.0, 0), Vector3(left, 53.0, 0), 0.55, 7.0)
	m.commit(mesh)
	mesh.surface_set_material(0, _props())
	return mesh


## A tunnel arch: a hoop of blue light round our side of the tunnel.
static func _arch(half: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var m := RoadMesh.new()
	var r := half + 2.6 + 0.28
	var l := -(half + 1.6) + 0.5
	var pts: Array[Vector2] = [Vector2(l, 0.95), Vector2(l, 4.7), Vector2(l + 1.2, 6.0), Vector2(r - 1.4, 6.0), Vector2(r, 4.6), Vector2(r, 0.95)]
	for ring in 3:
		var z := -1.1 * ring
		for i in pts.size() - 1:
			m.beam(Vector3(pts[i].x, pts[i].y, z), Vector3(pts[i + 1].x, pts[i + 1].y, z), 0.055, 4.0)
	m.commit(mesh)
	mesh.surface_set_material(0, _props())
	return mesh


## A steel truss across our carriageway with lit signs: two over wide roads, one over narrow.
static func _gantry(half: float, place: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var m := RoadMesh.new()
	var x0 := -(half + 1.6)
	var x1 := half + 3.6
	for x: float in [x0, x1]:
		m.beam(Vector3(x, 0, -0.5), Vector3(x, 8.2, -0.5), 0.13, 1.0)
		m.beam(Vector3(x, 0, 0.5), Vector3(x, 8.2, 0.5), 0.13, 1.0)
	for y: float in [7.1, 8.2]:
		for z: float in [-0.5, 0.5]:
			m.beam(Vector3(x0, y, z), Vector3(x1, y, z), 0.08, 1.0)
	var bays := 2 * int(round((x1 - x0) / 3.0))
	for i in bays:
		var a := lerpf(x0, x1, float(i) / bays)
		var b := lerpf(x0, x1, float(i + 1) / bays)
		var up := i % 2 == 0
		for z: float in [-0.5, 0.5]:
			m.beam(Vector3(a, 7.1 if up else 8.2, z), Vector3(b, 8.2 if up else 7.1, z), 0.045, 1.0)
	# [left edge, right edge, which half of the atlas]
	var signs: Array = [[-7.6, -1.2, 0], [0.9, 9.3, 1]]
	if half < 7.0:
		signs = [[-half + 0.2, -half + 4.6, 0], [-half + 5.2, -half + 11.4, 1]] if half > 5.0 else [[-3.2, 3.8, 1]]
	var row := 0.5 if place == Places.CANYON else 0.0
	for sg: Array in signs:
		m.box(Vector3(sg[0], 5.75, 0.62), Vector3(sg[1], 8.95, 0.74), 1.0)
	m.commit(mesh)
	mesh.surface_set_material(0, _props())
	m = RoadMesh.new()
	for sg: Array in signs:
		var tall := minf(3.0, (float(sg[1]) - float(sg[0]) - 0.2) * (0.60 if sg[2] == 0 else 0.45))
		var y := 7.35 - tall * 0.5
		_face(m, sg[0] + 0.1, sg[1] - 0.1, y, y + tall, Rect2(0.0, row, 0.43, 0.5) if sg[2] == 0 else Rect2(0.43, row, 0.57, 0.5))
	m.commit(mesh)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = load("res://assets/tex/signs.png")
	sm.albedo_color = Color(1.15, 1.15, 1.15)
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh.surface_set_material(1, sm)
	return mesh


## Canyon walls either side, flat here; the shader raises them. UV2.x is the distance out from
## the road's edge, signed by side.
static func terrain(half: float) -> ArrayMesh:
	var m := RoadMesh.new()
	var out: Array[float] = [0.0, 1.5, 4.0, 7.5, 12.0, 18.0, 26.0, 36.0, 49.0, 66.0, 88.0, 116.0, 150.0, 190.0]
	var rows := 16
	for side: float in [1.0, -1.0]:
		var edge := half + 2.75 if side > 0.0 else -(half + 1.6) * 2.0 - half - 2.75
		var base := m.v.size()
		for i in rows + 1:
			for d in out:
				m.v.append(Vector3(edge + side * d, 0.0, -L * i / rows))
				m.n.append(Vector3.UP)
				m.uv.append(Vector2.ZERO)
				m.uv2.append(Vector2(side * (d + 0.001), 0.0))
		var w := out.size()
		for i in rows:
			for j in w - 1:
				var a := base + i * w + j
				if side > 0.0:
					m.idx.append_array([a, a + w, a + w + 1, a, a + w + 1, a + 1])
				else:
					m.idx.append_array([a, a + w + 1, a + w, a, a + 1, a + w + 1])
	var mesh := ArrayMesh.new()
	m.commit(mesh)
	return mesh


## A fir, one metre tall: three ragged cones on a trunk.
static func pine() -> ArrayMesh:
	var m := RoadMesh.new()
	for cone: Array in [[0.10, 0.55, 0.24], [0.33, 0.78, 0.18], [0.56, 1.0, 0.12]]:
		for i in 6:
			var a := TAU * i / 6.0
			var b := TAU * (i + 1) / 6.0
			var p := Vector3(cos(a) * cone[2], cone[0], sin(a) * cone[2])
			var q := Vector3(cos(b) * cone[2], cone[0], sin(b) * cone[2])
			var k := m.v.size()
			m.v.append_array([p, Vector3(0, cone[1], 0), q])
			var n := (Vector3(p.x + q.x, 0, p.z + q.z).normalized() + Vector3(0, 0.5, 0)).normalized()
			for _c in 3:
				m.n.append(n)
				m.uv.append(Vector2.ZERO)
				m.uv2.append(Vector2.ZERO)
			m.idx.append_array([k, k + 1, k + 2])
	var mesh := ArrayMesh.new()
	m.commit(mesh)
	return mesh


static func _face(m: RoadMesh, x0: float, x1: float, y0: float, y1: float, r: Rect2) -> void:
	var k := m.v.size()
	m.v.append_array([Vector3(x0, y0, 0.76), Vector3(x1, y0, 0.76), Vector3(x1, y1, 0.76), Vector3(x0, y1, 0.76)])
	m.uv.append_array([Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position])
	for _i in 4:
		m.n.append(Vector3.BACK)
		m.uv2.append(Vector2.ZERO)
	m.idx.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
