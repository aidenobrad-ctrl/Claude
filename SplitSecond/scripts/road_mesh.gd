class_name RoadMesh
## Builds the straight 80 m stretch that Road bends, and the overhead gantry.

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


static func stretch() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Surface 0: asphalt, both carriageways.
	var m := RoadMesh.new()
	var cols: Array[float] = [-30.0, -25.0, -20.0, -15.0, -9.6, -5.0, 0.0, 5.0, 10.8]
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
	m.jersey(-9.6)
	m.jersey(10.6)
	m.jersey(-29.8)
	var top: Array[Vector2] = [Vector2(10.47, 0.90), Vector2(10.47, 0.955), Vector2(10.55, 0.965)]
	m.rail(top, 4.0, 10)
	var top_l: Array[Vector2] = [Vector2(-29.75, 0.965), Vector2(-29.67, 0.955), Vector2(-29.67, 0.90)]
	m.rail(top_l, 4.0, 10)
	# A handrail over the outer wall.
	m.rail([Vector2(10.66, 1.25), Vector2(10.60, 1.31), Vector2(10.54, 1.25), Vector2(10.60, 1.19), Vector2(10.66, 1.25)] as Array[Vector2], 1.0, 10)
	for i in 16:
		var s := 2.5 + 5.0 * i
		m.box(Vector3(10.57, 0.9, -s - 0.03), Vector3(10.63, 1.25, -s + 0.03), 1.0)
	for i in 8:
		var s := 5.0 + 10.0 * i
		m.box(Vector3(10.38, 0.55, -s - 0.05), Vector3(10.42, 0.65, -s + 0.05), 3.0)
		m.box(Vector3(-9.42, 0.55, -s - 0.05), Vector3(-9.38, 0.65, -s + 0.05), 3.0)
	for s: float in [0.0, 40.0]:
		m.lamp(11.1, 7.4, s)
		m.lamp(-30.3, -26.6, s)
	for s: float in [20.0, 60.0]:
		m.lamp(-9.6, -6.4, s)
		m.lamp(-9.6, -12.8, s)
	for i in 3:
		var z0 := 8.0 + 26.6 * i
		var r := 0.13 + 0.31 * i
		m.box(Vector3(-0.88, 0.25, -2.2), Vector3(0.88, 0.95, 2.2), 5.0, z0, r)
		m.box(Vector3(-0.68, 0.95, -0.9), Vector3(0.68, 1.42, 1.3), 5.0, z0, r)
	m.commit(mesh)
	# Surface 2: halos and light shafts.
	m = RoadMesh.new()
	for s: float in [0.0, 20.0, 40.0, 60.0]:
		var right := int(s / 20.0) % 2 == 0
		for u: float in ([7.4, -26.6] if right else [-6.4, -12.8]):
			m.sprite(Vector3(u, 9.62, -s), 0.0)
			m.sprite(Vector3(u, 9.62, -s), 1.0)
	for i in 3:
		var z0 := 8.0 + 26.6 * i
		var r := 0.13 + 0.31 * i
		for x: float in [-0.65, 0.65]:
			m.sprite(Vector3(x, 0.66, 2.3), 2.0, z0, r)
			m.sprite(Vector3(x, 0.03, 2.4), 3.0, z0, r)
	m.commit(mesh, true)
	return mesh


## A steel truss across our carriageway with two lit signs.
static func gantry() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var m := RoadMesh.new()
	for x: float in [-9.6, 11.6]:
		m.beam(Vector3(x, 0, -0.5), Vector3(x, 8.2, -0.5), 0.13, 1.0)
		m.beam(Vector3(x, 0, 0.5), Vector3(x, 8.2, 0.5), 0.13, 1.0)
	for y: float in [7.1, 8.2]:
		for z: float in [-0.5, 0.5]:
			m.beam(Vector3(-9.6, y, z), Vector3(11.6, y, z), 0.08, 1.0)
	for i in 14:
		var x0 := -9.6 + 21.2 * i / 14.0
		var x1 := -9.6 + 21.2 * (i + 1) / 14.0
		var up := i % 2 == 0
		m.beam(Vector3(x0, 7.1 if up else 8.2, 0.5), Vector3(x1, 8.2 if up else 7.1, 0.5), 0.045, 1.0)
		m.beam(Vector3(x0, 7.1 if up else 8.2, -0.5), Vector3(x1, 8.2 if up else 7.1, -0.5), 0.045, 1.0)
	m.box(Vector3(-7.6, 5.75, 0.62), Vector3(-1.2, 8.95, 0.74), 1.0)
	m.box(Vector3(0.9, 5.75, 0.62), Vector3(9.3, 8.95, 0.74), 1.0)
	m.commit(mesh)
	var props := ShaderMaterial.new()
	props.shader = load("res://shaders/props.gdshader")
	props.set_shader_parameter("noise", load("res://assets/tex/asphalt.png"))
	mesh.surface_set_material(0, props)
	# Sign faces: u spans the atlas, sign_shift picks the row.
	m = RoadMesh.new()
	_face(m, -7.5, -1.3, 5.85, 8.85, Rect2(0.0, 0.0, 0.43, 0.5))
	_face(m, 1.0, 9.2, 5.85, 8.85, Rect2(0.43, 0.0, 0.57, 0.5))
	m.commit(mesh)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = load("res://assets/tex/signs.png")
	sm.albedo_color = Color(1.15, 1.15, 1.15)
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh.surface_set_material(1, sm)
	return mesh


static func _face(m: RoadMesh, x0: float, x1: float, y0: float, y1: float, r: Rect2) -> void:
	var k := m.v.size()
	m.v.append_array([Vector3(x0, y0, 0.76), Vector3(x1, y0, 0.76), Vector3(x1, y1, 0.76), Vector3(x0, y1, 0.76)])
	m.uv.append_array([Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position])
	for _i in 4:
		m.n.append(Vector3.BACK)
		m.uv2.append(Vector2.ZERO)
	m.idx.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
