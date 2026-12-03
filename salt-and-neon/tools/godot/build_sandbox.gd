## Generates the Phase 1 sandbox ("Seaside Promenade") and its materials.
##   godot --headless --path . res://tools/godot/build_sandbox.tscn
## (run as a scene, not with -s, so autoload names resolve in level scripts)
## Output: scenes/levels/sandbox_phase1.tscn, assets/materials/*.tres,
## scenes/world/env_day_clear.tres. The result is a normal scene that can be
## edited in the editor; re-running this script overwrites it.
##
## Layout (metres, Y up, -Z = north = ocean). Promenade deck top is y = 0.8.
##   ocean + beach      z < -8      sand slopes from 0.8 to -5.4 (water at 0)
##   pier               x -24..-20  out to z = -68
##   promenade          z -8..40    pavers; grass park in the west
##   pool               x 10..22, z 8..24, water at 0.6, deep end north
##   diving platform    6 m above the deck, overhanging the pool
##   ramps              15/30/40/55 degrees on the grass
##   step blocks        0.15 .. 1.5 m, labelled, at z = 14
##   alley              x 31..33.4, walls 6 m tall (camera collision)
##   street + building  z 40..60 with the neon sign
extends Node

const MAT_DIR := "res://assets/materials/"
const OUT_SCENE := "res://scenes/levels/sandbox_phase1.tscn"
const ENV_PATH := "res://scenes/world/env_day_clear.tres"
const DECK := 0.8

var level: Node3D
var geo: Node3D
var props: Node3D
var mats := {}


func _ready() -> void:
	_make_materials()
	level = Node3D.new()
	level.name = "SandboxPhase1"
	level.set_script(load("res://src/world/sandbox_level.gd"))
	geo = _child(level, Node3D.new(), "Geometry")
	props = _child(level, Node3D.new(), "Props")
	_environment()
	_ground()
	_pool()
	_pier()
	_diving_platform()
	_test_course()
	_alley_and_building()
	_palms()
	_water()
	_actors()
	_own(level, level)
	var ps := PackedScene.new()
	var err := ps.pack(level)
	if err == OK:
		err = ResourceSaver.save(ps, OUT_SCENE)
	print("sandbox saved: ", error_string(err), " nodes=", _count(level))
	level.free()
	get_tree().quit(0 if err == OK else 1)


#region helpers

func _child(parent: Node, node: Node, node_name: String) -> Node:
	node.name = node_name
	parent.add_child(node)
	return node


func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		if c.scene_file_path == "":
			_own(c, owner_node)


func _count(node: Node) -> int:
	var n := 1
	for c in node.get_children():
		n += _count(c)
	return n


func _save(res: Resource, file_name: String) -> Resource:
	var path := MAT_DIR + file_name + ".tres"
	var err := ResourceSaver.save(res, path)
	assert(err == OK, "could not save " + path)
	return load(path)


func _ground_mat(file_name: String, tex: String, tile: float, tint := Color.WHITE) -> Material:
	var m := StandardMaterial3D.new()
	var base := "res://assets/textures/ground/" + tex
	m.albedo_texture = load(base + "_color.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "_normal.jpg")
	m.roughness_texture = load(base + "_rough.jpg")
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _save(m, file_name)


func _flat_mat(file_name: String, color: Color, roughness := 0.8, metallic := 0.0, emission := Color.BLACK, emission_energy := 0.0, double_sided := false) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _save(m, file_name)


func _water_mat(file_name: String, shallow: Color, deep: Color, depth_fade: float, clarity: float) -> Material:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/water.gdshader")
	m.set_shader_parameter(&"shallow_color", shallow)
	m.set_shader_parameter(&"deep_color", deep)
	m.set_shader_parameter(&"depth_fade", depth_fade)
	m.set_shader_parameter(&"clarity_depth", clarity)
	for slot in [[&"normal_a", 0.012, 11], [&"normal_b", 0.02, 23]]:
		var noise := FastNoiseLite.new()
		noise.seed = slot[2]
		noise.frequency = slot[1]
		noise.fractal_octaves = 3
		var tex := NoiseTexture2D.new()
		tex.width = 512
		tex.height = 512
		tex.seamless = true
		tex.as_normal_map = true
		tex.bump_strength = 5.0
		tex.noise = noise
		m.set_shader_parameter(slot[0], tex)
	return _save(m, file_name)


func _make_materials() -> void:
	DirAccess.make_dir_recursive_absolute(MAT_DIR)
	mats.sand = _ground_mat("sand", "sand_Ground080", 6.0, Color(1.0, 0.97, 0.9))
	mats.grass = _ground_mat("grass", "grass_Grass004", 4.0)
	mats.asphalt = _ground_mat("asphalt", "asphalt_Asphalt026C", 6.0, Color(0.8, 0.8, 0.82))
	mats.pavers = _ground_mat("pavers", "pavers_PavingStones130", 3.0, Color(1.0, 0.93, 0.88))
	mats.concrete = _ground_mat("concrete", "concrete_Concrete034", 4.0)
	mats.concrete_pink = _ground_mat("concrete_pink", "concrete_Concrete034", 4.0, Color(1.0, 0.78, 0.8))
	mats.tiles = _ground_mat("pool_tiles", "pool_tiles_Tiles107", 1.5, Color(0.75, 0.92, 1.0))
	mats.wood = _flat_mat("wood_deck", Color(0.52, 0.38, 0.26), 0.85)
	mats.trunk = _flat_mat("palm_trunk", Color(0.45, 0.34, 0.24), 0.9)
	mats.frond = _flat_mat("palm_frond", Color(0.2, 0.5, 0.18), 0.7, 0.0, Color.BLACK, 0.0, true)
	mats.coconut = _flat_mat("coconut", Color(0.35, 0.25, 0.12), 0.6)
	mats.glass = _flat_mat("glass_dark", Color(0.08, 0.12, 0.18), 0.08, 0.6)
	mats.metal = _flat_mat("metal_white", Color(0.92, 0.92, 0.9), 0.35, 0.8)
	mats.neon_pink = _flat_mat("neon_pink", Color(1.0, 0.2, 0.6), 0.5, 0.0, Color(1.0, 0.2, 0.6), 6.0)
	mats.neon_cyan = _flat_mat("neon_cyan", Color(0.2, 1.0, 0.95), 0.5, 0.0, Color(0.2, 1.0, 0.95), 6.0)
	mats.marker = _flat_mat("marker_yellow", Color(1.0, 0.82, 0.2), 0.6)
	mats.ocean = _water_mat("water_ocean", Color(0.12, 0.72, 0.72), Color(0.02, 0.16, 0.3), 6.0, 1.8)
	mats.pool = _water_mat("water_pool", Color(0.35, 0.9, 0.95), Color(0.05, 0.45, 0.7), 3.5, 3.0)


func _box(node_name: String, center: Vector3, size: Vector3, mat: Material, parent: Node3D = null, collide := true, rot_deg := Vector3.ZERO) -> Node3D:
	var body: Node3D = StaticBody3D.new() if collide else Node3D.new()
	body.name = node_name
	body.position = center
	body.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
	(parent if parent else geo).add_child(body)
	return body


## Box from min corner to max corner (axis aligned).
func _aabb(node_name: String, from: Vector3, to: Vector3, mat: Material, parent: Node3D = null, collide := true) -> Node3D:
	return _box(node_name, (from + to) * 0.5, (to - from).abs(), mat, parent, collide)


## Convex prism: a polygon in the (z, y) plane extruded from x0 to x1.
## Any polygon winding works; faces are oriented outward from the centroid
## (Godot treats clockwise triangles as front faces).
func _prism(node_name: String, zy: PackedVector2Array, x0: float, x1: float, mat: Material, parent: Node3D = null) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := zy.size()
	var c2 := Vector2.ZERO
	for p in zy:
		c2 += p
	c2 /= n
	var centroid := Vector3((x0 + x1) * 0.5, c2.y, c2.x)
	var tris: Array = []  # [v0, v1, v2, outward_normal]
	for side in [x0, x1]:
		var normal := Vector3(-1, 0, 0) if side == x0 else Vector3(1, 0, 0)
		for i in range(1, n - 1):
			tris.append([Vector3(side, zy[0].y, zy[0].x), Vector3(side, zy[i].y, zy[i].x), Vector3(side, zy[i + 1].y, zy[i + 1].x), normal])
	for i in n:
		var a := zy[i]
		var b := zy[(i + 1) % n]
		var q := [Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x)]
		var normal: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[3] - q[0]).normalized()
		var mid: Vector3 = (q[0] + q[2]) * 0.5
		if normal.dot(mid - centroid) < 0.0:
			normal = -normal
		tris.append([q[0], q[1], q[2], normal])
		tris.append([q[0], q[2], q[3], normal])
	for t in tris:
		var v0: Vector3 = t[0]
		var v1: Vector3 = t[1]
		var v2: Vector3 = t[2]
		var nn: Vector3 = t[3]
		if (v1 - v0).cross(v2 - v0).dot(nn) > 0.0:
			var tmp := v1
			v1 = v2
			v2 = tmp
		for v in [v0, v1, v2]:
			st.set_normal(nn)
			st.add_vertex(v)
	var mesh := st.commit()
	var body := StaticBody3D.new()
	body.name = node_name
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for p in zy:
		pts.append(Vector3(x0, p.y, p.x))
		pts.append(Vector3(x1, p.y, p.x))
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	(parent if parent else geo).add_child(body)
	return body


func _label(text: String, pos: Vector3, size := 48, color := Color(1, 1, 1), yaw_deg := 0.0, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.name = "Label_" + text.validate_node_name().replace(" ", "_")
	l.text = text
	l.position = pos
	l.rotation_degrees.y = yaw_deg
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.double_sided = false  # signs read from one side; hide the mirrored back
	(parent if parent else props).add_child(l)
	return l

#endregion


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr")
	sky_mat.energy_multiplier = 1.0
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.82, 0.95)
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.0
	DirAccess.make_dir_recursive_absolute(ENV_PATH.get_base_dir())
	ResourceSaver.save(env, ENV_PATH)
	var we := WorldEnvironment.new()
	we.environment = load(ENV_PATH)
	_child(level, we, "WorldEnvironment")

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 152.0, 0.0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	_child(level, sun, "Sun")


func _ground() -> void:
	var b := -3.0
	_aabb("ParkGrass", Vector3(-40, b, -8), Vector3(-10, DECK, 40), mats.grass)
	_aabb("PromenadeWest", Vector3(-10, b, -8), Vector3(10, DECK, 40), mats.pavers)
	_aabb("PromenadeEast", Vector3(22, b, -8), Vector3(40, DECK, 40), mats.pavers)
	_aabb("PoolNorthDeck", Vector3(10, b, -8), Vector3(22, DECK, 8), mats.pavers)
	_aabb("PoolSouthDeck", Vector3(10, b, 24), Vector3(22, DECK, 40), mats.pavers)
	_aabb("Street", Vector3(-120, b, 40), Vector3(120, DECK - 0.02, 52), mats.asphalt)
	_aabb("Curb", Vector3(-120, b, 39.7), Vector3(120, DECK + 0.12, 40.0), mats.concrete)
	_aabb("FillWest", Vector3(-120, b, -8), Vector3(-40, DECK, 40), mats.grass)
	_aabb("FillEast", Vector3(40, b, -8), Vector3(120, DECK, 40), mats.grass)
	_aabb("FillSouth", Vector3(-120, b, 52), Vector3(120, DECK, 140), mats.grass)
	# Beach: slopes from the promenade (0.8) to the sea floor (-5.4) over 62 m.
	_prism("Beach", PackedVector2Array([Vector2(-8, DECK), Vector2(-8, -6.5), Vector2(-70, -6.5), Vector2(-70, -5.4)]), -120, 120, mats.sand)
	_aabb("SeaFloor", Vector3(-120, -6.5, -260), Vector3(120, -5.4, -70), mats.sand)
	_aabb("SeaWall", Vector3(-120, b, -8.4), Vector3(120, DECK + 0.25, -8.0), mats.concrete)
	_label("THE GULF OF PALMERA", Vector3(0, 1.6, -8.5), 40, Color(1, 1, 1), 0)


func _pool() -> void:
	var pool := _child(geo, Node3D.new(), "Pool") as Node3D
	# Deep end (2.6 m of water) then a slope up to the shallow end (1.0 m).
	_aabb("DeepFloor", Vector3(10, -3.0, 8), Vector3(22, -2.0, 14), mats.tiles, pool)
	_prism("ShallowSlope", PackedVector2Array([Vector2(14, -2.0), Vector2(14, -3.0), Vector2(24, -3.0), Vector2(24, -0.4)]), 10, 22, mats.tiles, pool)
	# Wall liners so the sides read as tile, not pavers.
	_aabb("LinerWest", Vector3(10.0, -3.0, 8), Vector3(10.06, DECK - 0.01, 24), mats.tiles, pool, false)
	_aabb("LinerEast", Vector3(21.94, -3.0, 8), Vector3(22.0, DECK - 0.01, 24), mats.tiles, pool, false)
	_aabb("LinerNorth", Vector3(10, -3.0, 8.0), Vector3(22, DECK - 0.01, 8.06), mats.tiles, pool, false)
	_aabb("LinerSouth", Vector3(10, -3.0, 23.94), Vector3(22, DECK - 0.01, 24.0), mats.tiles, pool, false)
	# Entry steps in the shallow south-east corner (0.3 m rise each).
	for i in range(1, 5):
		var top := -0.4 + 0.3 * i
		_aabb("Step%d" % i, Vector3(18.5, -0.5, 24.0 - 0.9 * (5 - i)), Vector3(21.94, top, 23.94), mats.tiles, pool)
	_label("POOL - deep end 2.6 m", Vector3(16, 1.6, 7.6), 40, Color(0.7, 1, 1), 180)


func _pier() -> void:
	var pier := _child(geo, Node3D.new(), "Pier") as Node3D
	_aabb("Deck", Vector3(-24, DECK - 0.25, -60), Vector3(-20, DECK, -8.4), mats.wood, pier)
	_aabb("EndDeck", Vector3(-27, DECK - 0.25, -68), Vector3(-17, DECK, -60), mats.wood, pier)
	var z := -12.0
	while z > -68.0:
		for x in [-23.7, -20.3]:
			_box("Pile", Vector3(x, -2.6, z), Vector3(0.35, 6.4, 0.35), mats.wood, pier)
		z -= 6.0
	_label("PIER - jump in", Vector3(-22, 2.0, -66), 48, Color(1, 0.9, 0.6), 0)


func _diving_platform() -> void:
	var dive := _child(geo, Node3D.new(), "DivingPlatform") as Node3D
	var x0 := 12.0
	var x1 := 14.4
	# 24 steps of 0.25 m rise / 0.3 m run, climbing north from z = 39.
	for k in range(1, 25):
		var z_hi := 39.0 - 0.3 * (k - 1)
		_aabb("Stair%02d" % k, Vector3(x0, DECK, z_hi - 0.3), Vector3(x1, DECK + 0.25 * k, z_hi), mats.concrete, dive)
	var top := DECK + 6.0
	_aabb("Platform", Vector3(x0, top - 0.3, 16.0), Vector3(x1, top, 31.8), mats.concrete, dive)
	for z in [25.0, 28.5, 31.5]:
		_box("Column", Vector3((x0 + x1) * 0.5, (DECK + top - 0.3) * 0.5, z), Vector3(0.5, top - 0.3 - DECK, 0.5), mats.metal, dive)
	_label("6 m DIVE", Vector3(13.2, top + 1.0, 16.5), 48, Color(1, 0.55, 0.75), 180)


func _test_course() -> void:
	var course := _child(geo, Node3D.new(), "TestCourse") as Node3D
	# Ramps climbing north from z = 34, 2.5 m tall, each with a landing on top.
	var h := 2.5
	var ramps := [[15.0, -36.0], [30.0, -31.0], [40.0, -26.0], [55.0, -21.0]]
	for r in ramps:
		var deg: float = r[0]
		var cx: float = r[1]
		var length := h / tan(deg_to_rad(deg))
		var z0 := 34.0
		var z1 := z0 - length
		_prism("Ramp%d" % int(deg), PackedVector2Array([Vector2(z0, DECK), Vector2(z1, DECK + h), Vector2(z1, DECK)]), cx - 1.75, cx + 1.75, mats.concrete, course)
		_aabb("RampTop%d" % int(deg), Vector3(cx - 1.75, DECK, z1 - 3.0), Vector3(cx + 1.75, DECK + h, z1), mats.concrete, course)
		_label("%d°" % int(deg), Vector3(cx, DECK + 0.6, z0 + 0.6), 64, Color(1, 1, 0.6), 0, course)
	# Step blocks: auto step-up up to 0.36 m, jump above that.
	var heights := [0.15, 0.3, 0.45, 0.6, 1.0, 1.5]
	for i in heights.size():
		var hh: float = heights[i]
		var x := -8.0 + 2.5 * i
		_aabb("Block%d" % int(hh * 100), Vector3(x - 0.8, DECK, 13.2), Vector3(x + 0.8, DECK + hh, 14.8), mats.marker, course)
		_label("%.2f m" % hh, Vector3(x, DECK + hh + 0.35, 12.9), 40, Color(1, 1, 1), 180, course)
	# Ordinary stairs (0.17 m rise) to a terrace.
	for k in range(1, 11):
		var z_lo := 21.2 + 0.28 * (k - 1)
		_aabb("TerraceStair%02d" % k, Vector3(-7.5, DECK, z_lo), Vector3(-4.5, DECK + 0.17 * k, 24.2), mats.concrete, course)
	_aabb("Terrace", Vector3(-9.0, DECK, 24.0), Vector3(-3.0, DECK + 1.7, 30.0), mats.concrete, course)
	# Moving platform over the grass.
	var plat := AnimatableBody3D.new()
	plat.name = "MovingPlatform"
	plat.set_script(load("res://src/world/moving_platform.gd"))
	plat.set(&"travel", Vector3(12.0, 0.0, 0.0))
	plat.set(&"period", 8.0)
	plat.position = Vector3(-34.0, DECK + 0.6, 6.0)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var bm := BoxMesh.new()
	bm.size = Vector3(3, 0.4, 3)
	mi.mesh = bm
	mi.material_override = mats.neon_cyan
	plat.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var bs := BoxShape3D.new()
	bs.size = Vector3(3, 0.4, 3)
	cs.shape = bs
	plat.add_child(cs)
	course.add_child(plat)


func _alley_and_building() -> void:
	var city := _child(geo, Node3D.new(), "City") as Node3D
	_aabb("AlleyWallWest", Vector3(30.0, DECK, -4.0), Vector3(31.0, DECK + 6.0, 14.0), mats.concrete_pink, city)
	_aabb("AlleyWallEast", Vector3(33.4, DECK, -4.0), Vector3(34.4, DECK + 6.0, 14.0), mats.concrete_pink, city)
	_aabb("AlleyRoof", Vector3(30.0, DECK + 6.0, 6.0), Vector3(34.4, DECK + 6.4, 14.0), mats.concrete, city)
	_box("AlleyNeon", Vector3(30.98, DECK + 3.2, 0.0), Vector3(0.06, 0.12, 6.0), mats.neon_pink, city, false)
	_box("AlleyNeon2", Vector3(33.42, DECK + 3.6, 3.0), Vector3(0.06, 0.12, 6.0), mats.neon_cyan, city, false)
	_label("ALLEY", Vector3(32.2, DECK + 4.6, -4.2), 64, Color(3.0, 0.6, 2.0), 180, city)
	# Hotel facade across the street with the title sign.
	_aabb("Hotel", Vector3(-40.0, DECK, 54.0), Vector3(40.0, DECK + 14.0, 62.0), mats.concrete_pink, city)
	for i in 4:
		var y := DECK + 2.5 + 3.0 * i
		_aabb("HotelGlass%d" % i, Vector3(-38.0, y, 53.9), Vector3(38.0, y + 1.6, 54.0), mats.glass, city, false)
	_aabb("HotelNeonStripe", Vector3(-38.0, DECK + 13.0, 53.85), Vector3(38.0, DECK + 13.2, 53.9), mats.neon_cyan, city, false)
	var sign_label := _label("SALT & NEON", Vector3(0.0, DECK + 15.6, 53.8), 360, Color(3.2, 0.55, 2.2), 180, city)
	sign_label.outline_modulate = Color(0.25, 0.0, 0.2, 1.0)
	sign_label.outline_size = 24


func _palm(at: Vector3, height: float, lean_deg: float, yaw_deg: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var palm := StaticBody3D.new()
	palm.name = "Palm"
	palm.position = at
	palm.rotation_degrees = Vector3(0, yaw_deg, 0)
	props.add_child(palm)
	var lean := deg_to_rad(lean_deg)
	var segs := 5
	var top := Vector3.ZERO
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var p0 := Vector3(0, height * t0, sin(lean) * height * t0 * t0)
		var p1 := Vector3(0, height * t1, sin(lean) * height * t1 * t1)
		var mi := MeshInstance3D.new()
		mi.name = "Trunk%d" % i
		var cyl := CylinderMesh.new()
		cyl.top_radius = lerpf(0.2, 0.12, t1)
		cyl.bottom_radius = lerpf(0.22, 0.13, t0)
		cyl.height = p0.distance_to(p1) + 0.05
		cyl.radial_segments = 8
		cyl.rings = 1
		mi.mesh = cyl
		mi.material_override = mats.trunk
		mi.position = (p0 + p1) * 0.5
		mi.basis = Basis(Quaternion(Vector3.UP, (p1 - p0).normalized()))
		palm.add_child(mi)
		top = p1
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var cap := CylinderShape3D.new()
	cap.radius = 0.2
	cap.height = height * 0.6
	cs.shape = cap
	cs.position = Vector3(0, height * 0.3, 0)
	palm.add_child(cs)
	var crown := Node3D.new()
	crown.name = "Crown"
	crown.position = top
	palm.add_child(crown)
	for k in 8:
		var frond := MeshInstance3D.new()
		frond.name = "Frond%d" % k
		var fm := PrismMesh.new()
		fm.size = Vector3(0.7, 2.8, 0.04)
		frond.mesh = fm
		frond.material_override = mats.frond
		var yaw := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
		var droop := deg_to_rad(rng.randf_range(12.0, 42.0))
		# PrismMesh points along +Y (apex = frond tip): lay it flat, aim it
		# outward and down, then centre it half a length from the crown.
		frond.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, droop) * Basis(Vector3.RIGHT, PI * 0.5)
		frond.position = frond.basis * Vector3.UP * 1.35
		frond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		crown.add_child(frond)
	for k in 3:
		var nut := MeshInstance3D.new()
		nut.name = "Coconut%d" % k
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.22
		sm.radial_segments = 8
		sm.rings = 4
		nut.mesh = sm
		nut.material_override = mats.coconut
		nut.position = Basis(Vector3.UP, TAU * k / 3.0) * Vector3(0, -0.25, 0.16)
		crown.add_child(nut)


func _palms() -> void:
	var i := 0
	for x in range(-38, 40, 7):
		if absf(x + 22.0) < 3.0:
			continue
		_palm(Vector3(x, DECK, -6.0), 6.5 + (i % 3) * 0.8, 6.0 + (i % 4) * 3.0, (i * 47) % 360, 100 + i)
		i += 1
	for p in [Vector3(8.5, DECK, 6.0), Vector3(23.5, DECK, 6.0), Vector3(8.5, DECK, 26.0), Vector3(-14.0, DECK, 36.0), Vector3(-2.0, DECK, 36.0)]:
		_palm(p, 5.5 + (i % 3) * 0.6, 8.0, (i * 61) % 360, 200 + i)
		i += 1


func _water() -> void:
	var water := _child(level, Node3D.new(), "Water") as Node3D
	var water_script: Script = load("res://src/world/water_volume.gd")
	var ocean: Node3D = water_script.new()
	ocean.name = "Ocean"
	ocean.position = Vector3(0, 0.0, -135.0)
	ocean.set(&"size", Vector3(240.0, 8.0, 250.0))
	ocean.set(&"subdivisions", 4)
	ocean.set(&"material", mats.ocean)
	water.add_child(ocean)
	var pool: Node3D = water_script.new()
	pool.name = "PoolWater"
	pool.position = Vector3(16.0, DECK - 0.2, 16.0)
	pool.set(&"size", Vector3(12.0, 3.6, 16.0))
	pool.set(&"subdivisions", 2)
	pool.set(&"material", mats.pool)
	water.add_child(pool)


func _actors() -> void:
	var character_scene: PackedScene = load("res://scenes/characters/character.tscn")
	var nadia := character_scene.instantiate()
	nadia.name = "Nadia"
	nadia.set(&"definition", load("res://data/characters/nadia.tres"))
	nadia.position = Vector3(0.0, DECK + 0.05, 6.0)
	nadia.rotation_degrees = Vector3(0, 180, 0)
	level.add_child(nadia)
	var cal := character_scene.instantiate()
	cal.name = "Cal"
	cal.set(&"definition", load("res://data/characters/cal.tres"))
	cal.position = Vector3(2.4, DECK + 0.05, 7.4)
	cal.rotation_degrees = Vector3(0, 200, 0)
	level.add_child(cal)

	var cam: Node3D = (load("res://scenes/camera/third_person_camera.tscn") as PackedScene).instantiate()
	cam.name = "ThirdPersonCamera"
	cam.set(&"target", nadia)
	level.add_child(cam)

	var input := Node.new()
	input.name = "PlayerInput"
	input.set_script(load("res://src/characters/player_input.gd"))
	input.set(&"motor", nadia)
	input.set(&"camera", cam)
	level.add_child(input)

	var pilot := Node.new()
	pilot.name = "Autopilot"
	pilot.set_script(load("res://src/core/autopilot.gd"))
	pilot.set(&"motor", nadia)
	pilot.set(&"player_input", input)
	pilot.set(&"waypoints", PackedVector3Array([
		Vector3(0, DECK, 2), Vector3(-14, DECK, 2), Vector3(-14, DECK, 36), Vector3(7, DECK, 36),
		Vector3(7, DECK, 2), Vector3(0, 0.0, -20), Vector3(26, DECK, -2), Vector3(32.2, DECK, 12),
		Vector3(26, DECK, -2)]))
	level.add_child(pilot)

	var overlay := CanvasLayer.new()
	overlay.name = "DebugOverlay"
	overlay.set_script(load("res://src/core/debug_overlay.gd"))
	overlay.set(&"motor", nadia)
	level.add_child(overlay)

	level.set(&"player", nadia)
	level.set(&"camera_rig", cam)
