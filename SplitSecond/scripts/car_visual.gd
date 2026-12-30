class_name CarVisual
extends Node3D
## A car's looks: body, wheels, lamps, underglow and exhaust flames. Used by the player's
## car, the garage turntable and (body and effects only) traffic.

const WHEEL_NODES: Array[String] = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]

static var _parts := {}
static var _fx := {}

var id := ""
var meta := {}
var body: MeshInstance3D
var wheels: Array[MeshInstance3D] = []
var hubs := PackedVector3Array()
var mat: ShaderMaterial
var halo_mat: ShaderMaterial
var ground: MeshInstance3D
var ground_mat: ShaderMaterial
var flame_mat: ShaderMaterial
var flame: MeshInstance3D
var lamps: Array[SpotLight3D] = []
var flame_power := 0.0
var dents: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var dent_n := 0
var spin := 0.0


## Meshes of a model by node name.
static func parts(car: String) -> Dictionary:
	if not _parts.has(car):
		var root: Node = (load("res://assets/cars/%s.glb" % car) as PackedScene).instantiate()
		var d := {}
		for c in root.get_children():
			if c is MeshInstance3D:
				d[String(c.name)] = {"mesh": (c as MeshInstance3D).mesh, "pos": (c as MeshInstance3D).position}
		root.free()
		_parts[car] = d
	return _parts[car]


class Sprites:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func add(centre: Vector3, kind: float, side: float, size: Vector2) -> void:
		var k := v.size()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(centre)
			uv.append(c)
			uv2.append(Vector2(kind, side))
			col.append(Color(size.x * 0.1, size.y * 0.1, 0.0))
		idx.append_array([k, k + 2, k + 1, k, k + 3, k + 2])

	func mesh(reach: float) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.custom_aabb = AABB(Vector3(-reach, -1, -reach * 2.0), Vector3(reach * 2.0, 5, reach * 4.0))
		return m


## which: "ground" (shadow, beams, reflections), "halos", or "all" for traffic.
static func fx_mesh(car: String, which: String) -> ArrayMesh:
	var key := car + which
	if not _fx.has(key):
		var m: Dictionary = CarMeta.CARS[car]
		var s := Sprites.new()
		var w := float(m["width"]) * 0.5
		var zf := float(m["z_front"])
		var zr := float(m["z_rear"])
		var mid := (zf + zr) * 0.5
		var hl: Array = m["head"]
		var tl: Array = m["tail"]
		var hy := float(hl[1])
		var ty := float(tl[1])
		var hx := absf(float(hl[0]))
		var tx := absf(float(tl[0]))
		if which != "halos":
			s.add(Vector3(0, 0.012, mid), 0.0, 0.0, Vector2(w * 1.34, (zr - zf) * 0.5 * 1.12))
			s.add(Vector3(0, 0.02, zf - 13.0), 1.0, 0.0, Vector2(4.6, 13.2))
			if which == "ground":
				s.add(Vector3(0, 0.02, mid), 6.0, 0.0, Vector2(w * 2.0, (zr - zf) * 0.5 * 1.32))
			for side: float in [-1.0, 1.0]:
				s.add(Vector3(tx * side, 0.02, zr - 0.05), 2.0, side, Vector2(0.55, 9.0))
				s.add(Vector3(w * 0.8 * side, 0.02, zr - 0.05), 7.0, side, Vector2(0.45, 7.0))
		if which != "ground":
			for side: float in [-1.0, 1.0]:
				s.add(Vector3(hx * side, hy, zf + 0.12), 3.0, side, Vector2(0.75, 0.75))
				s.add(Vector3(tx * side, ty, zr - 0.10), 4.0, side, Vector2(0.62, 0.62))
				s.add(Vector3(w * 0.84 * side, ty, zr - 0.05), 5.0, side, Vector2(0.80, 0.80))
				s.add(Vector3(w * 0.88 * side, hy, zf + 0.35), 5.0, side, Vector2(0.60, 0.60))
		_fx[key] = s.mesh(16.0 if which != "halos" else 3.0)
	return _fx[key]


static func paint_material(car: String, paint: Color) -> ShaderMaterial:
	var m: Dictionary = CarMeta.CARS[car]
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/car.gdshader")
	sm.set_shader_parameter("paint", paint)
	sm.set_shader_parameter("accent", Color(str(m["accent"])))
	sm.set_shader_parameter("rim", Color(str(m["rim"])))
	sm.set_shader_parameter("caliper", Color(str(m["caliper"])))
	sm.set_shader_parameter("half_w", float(m["width"]) * 0.5)
	return sm


func setup(car: String, paint: Color, glow: Color, real_lights: bool) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	wheels.clear()
	lamps.clear()
	hubs = PackedVector3Array()
	id = car
	meta = CarMeta.CARS[car]
	mat = paint_material(car, paint)
	var p := parts(car)
	body = MeshInstance3D.new()
	body.mesh = p["Body"]["mesh"]
	body.material_override = mat
	add_child(body)
	for n in WHEEL_NODES:
		var w := MeshInstance3D.new()
		w.mesh = p[n]["mesh"]
		w.position = p[n]["pos"]
		w.material_override = mat
		add_child(w)
		wheels.append(w)
		hubs.append(p[n]["pos"])
	halo_mat = ShaderMaterial.new()
	halo_mat.shader = load("res://shaders/car_fx.gdshader")
	ground_mat = halo_mat.duplicate()
	var h := MeshInstance3D.new()
	h.mesh = fx_mesh(car, "halos")
	h.material_override = halo_mat
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(h)
	ground = MeshInstance3D.new()
	ground.mesh = fx_mesh(car, "ground")
	ground.material_override = ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ground)
	_flames()
	if real_lights:
		var hl: Array = meta["head"]
		for side: float in [-1.0, 1.0]:
			var l := SpotLight3D.new()
			l.position = Vector3(absf(float(hl[0])) * side, float(hl[1]), float(meta["z_front"]) - 0.12)
			l.rotation_degrees = Vector3(-2.6, -1.5 * side, 0)
			l.light_color = Color(0.86, 0.93, 1.0)
			l.light_energy = 9.0
			l.light_specular = 0.35
			l.spot_range = 95.0
			l.spot_attenuation = 0.9
			l.spot_angle = 23.0
			l.spot_angle_attenuation = 1.4
			add_child(l)
			lamps.append(l)
	set_glow(glow)


func _flames() -> void:
	var s := Sprites.new()
	var z := float(meta["z_rear"]) - 0.02
	var y := float(meta["clearance"]) + 0.12
	var xs: Array = meta["exhaust_x"]
	for side: float in [-1.0, 1.0]:
		var x := float(xs[0]) * side
		var k := s.v.size()
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			s.v.append(Vector3(x, y, z))
			s.uv.append(c)
			s.uv2.append(Vector2.ZERO)
			s.col.append(Color.WHITE)
		s.idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	flame = MeshInstance3D.new()
	flame.mesh = s.mesh(3.0)
	flame_mat = ShaderMaterial.new()
	flame_mat.shader = load("res://shaders/flame.gdshader")
	flame.material_override = flame_mat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visible = false
	add_child(flame)


func set_paint(c: Color) -> void:
	mat.set_shader_parameter("paint", c)


func set_glow(c: Color) -> void:
	mat.set_shader_parameter("glow_under", c)
	ground_mat.set_shader_parameter("under", c)


func set_studio(on: bool) -> void:
	mat.set_shader_parameter("studio", 1.0 if on else 0.0)


func set_brake(level: float) -> void:
	mat.set_shader_parameter("brake", level)
	halo_mat.set_shader_parameter("brake", level)
	ground_mat.set_shader_parameter("brake", level)


func set_head(level: float) -> void:
	mat.set_shader_parameter("head", level)
	halo_mat.set_shader_parameter("head", level)
	ground_mat.set_shader_parameter("head", 0.0 if lamps.size() > 0 else level)


## See-through on or off. `level` is how much of the car is drawn.
static func ghostly(m: ShaderMaterial, on: bool, level := 0.6) -> void:
	m.shader = load("res://shaders/car_ghost.gdshader" if on else "res://shaders/car.gdshader")
	if on:
		m.set_shader_parameter("ghost", level)


func set_ghost(on: bool) -> void:
	if mat:
		ghostly(mat, on)


## Crumples the body at a point in the world. It remembers the last four blows.
func add_dent(world_point: Vector3, depth: float) -> void:
	var p := to_local(world_point)
	var w := float(meta["width"]) * 0.5
	dents[dent_n % 4] = Vector4(clampf(p.x, -w, w), clampf(p.y, 0.35, 0.9), clampf(p.z, float(meta["z_front"]), float(meta["z_rear"])), clampf(depth, 0.05, 0.36))
	dent_n += 1
	mat.set_shader_parameter("dent", dents)


func clear_dents() -> void:
	dents = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	mat.set_shader_parameter("dent", dents)


## lift: how far the wheel has moved up from its design height.
func set_wheel(i: int, lift: float, steer: float) -> void:
	var w := wheels[i]
	w.position.y = hubs[i].y + lift
	if i < 2:
		w.rotation.y = -steer


func roll(delta_angle: float) -> void:
	spin = fposmod(spin - delta_angle, TAU)
	mat.set_shader_parameter("spin", spin)


func pop_flame(power: float) -> void:
	flame_power = maxf(flame_power, power)
	flame_mat.set_shader_parameter("seed", randf() * 20.0)


func fade_flame(delta: float) -> void:
	if flame_power <= 0.0 and not flame.visible:
		return
	flame_power = maxf(0.0, flame_power - delta * 7.0)
	flame.visible = flame_power > 0.0
	flame_mat.set_shader_parameter("power", flame_power)
