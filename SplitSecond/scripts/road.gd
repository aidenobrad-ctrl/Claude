class_name Road
extends Node3D
## The endless expressway: a ring of 80 m stretches, each the same mesh bent in the vertex
## shader, with matching physics surfaces. Positions along it are road coordinates: s metres
## along (a 64-bit float, so it never loses precision) and u metres right of the centre line.

const L := 80.0
const COUNT := 14
const BEHIND := 2
const LANE_W := 4.0
const SEG := 8                    # collision segments per stretch
const TUCK := 4.0                 # how far a wall's collision runs on behind the next one
const LAYER_ROAD := 1
const LAYER_WALL := 2
const BUILDINGS := 26
const PINES := 46
const SEA := -44.0                # height of the water under a bridge's deck
const SHIFT_AT := 1500.0          # recentre the world once the player is this far out


class Stretch:
	var idx := 0
	var s0 := 0.0
	var pos := Vector3.ZERO
	var th := 0.0
	var k0 := 0.0
	var k1 := 0.0
	var g0 := 0.0
	var g1 := 0.0
	var node: Node3D
	var mats: Array[ShaderMaterial] = []
	var road_shape: ConcavePolygonShape3D
	var wall_shape: ConcavePolygonShape3D
	var city: MultiMesh
	var gantry: Node3D

	func local(s: float, u: float) -> Vector3:
		var dk := (k1 - k0) / L
		var x := s * s * (0.5 * k0 + dk * s / 6.0)
		var xp := s * (k0 + 0.5 * dk * s)
		var y := s * (g0 + 0.5 * (g1 - g0) / L * s)
		var inv := 1.0 / sqrt(1.0 + xp * xp)
		return Vector3(x + u * inv, y, -s + u * xp * inv)

	func slope_x(s: float) -> float:
		return s * (k0 + 0.5 * (k1 - k0) / L * s)


var stretches: Array[Stretch] = []
var rng := RandomNumberGenerator.new()
var target_k := 0.0
var target_g := 0.0
var hold_k := 5
var hold_g := 4
var flow := 0.0                   # how far the oncoming traffic has driven

# Results of project().
var pr_s := 0.0
var pr_u := 0.0
var pr_heading := 0.0
var pr_k := 0.0
var pr_g := 0.0
var pr_y := 0.0

## The road being driven: which place, how many lanes, half their width, and where the walls are.
static var place := 0
static var lanes := 4
static var half := 8.0
static var wall_l := -9.3
static var wall_r := 10.3
static var look: Dictionary = Places.ALL[0]

static var _meshes := {}          # place and lanes -> [stretch, landmark, scenery]

var water: MeshInstance3D
var water_y := 0.0


static func choose(in_place: int, n_lanes: int) -> void:
	place = clampi(in_place, 0, Places.ALL.size() - 1)
	lanes = clampi(n_lanes, 2, 4)
	half = lanes * LANE_W * 0.5
	wall_l = -(half + 1.3)
	wall_r = half + 2.3
	look = Places.ALL[place]


func build(world_seed: int, in_place := 0, n_lanes := 4) -> void:
	choose(in_place, n_lanes)
	rng.seed = world_seed
	var tex: Texture2D = load("res://assets/tex/asphalt.png")
	var key := place * 10 + lanes
	if not _meshes.has(key):
		_meshes[key] = [RoadMesh.stretch(place, half), RoadMesh.landmark(place, half), RoadMesh.terrain(half) if place == Places.CANYON else null]
	var lamp: Vector3 = look["lamp"]
	var lc: Color = look["lamp_col"]
	RenderingServer.global_shader_parameter_set("road_dim", Vector4(half, lamp.x, lamp.y, 0.0))
	RenderingServer.global_shader_parameter_set("lamp_col", Vector4(lc.r, lc.g, lc.b, lamp.z))
	var pine: ArrayMesh = null
	var rock: ShaderMaterial = null
	if place == Places.CANYON:
		var pm := ShaderMaterial.new()
		pm.shader = load("res://shaders/pine.gdshader")
		pine = RoadMesh.pine()
		pine.surface_set_material(0, pm)
		rock = ShaderMaterial.new()
		rock.shader = load("res://shaders/terrain.gdshader")
		rock.set_shader_parameter("noise", tex)
	elif place == Places.BRIDGE:
		_sea(tex)
	var shaders: Array[Shader] = [load("res://shaders/road.gdshader"), load("res://shaders/props.gdshader"), load("res://shaders/halo.gdshader")]
	var city_mat := ShaderMaterial.new()
	city_mat.shader = load("res://shaders/building.gdshader")
	var cube := BoxMesh.new()
	cube.material = city_mat
	var asphalt := PhysicsMaterial.new()
	asphalt.friction = 0.75
	var concrete := PhysicsMaterial.new()
	concrete.friction = 0.18
	concrete.bounce = 0.05
	for i in COUNT:
		var c := Stretch.new()
		c.node = Node3D.new()
		add_child(c.node)
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes[key][0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 14.0 if place != Places.BRIDGE else 60.0
		for k in 3:
			var m := ShaderMaterial.new()
			m.shader = shaders[k]
			if k < 2:
				m.set_shader_parameter("noise", tex)
			if k == 0:
				m.set_shader_parameter("wet", look["wet"])
			mi.set_surface_override_material(k, m)
			c.mats.append(m)
		c.node.add_child(mi)
		if place == Places.CITY:
			c.city = MultiMesh.new()
			c.city.transform_format = MultiMesh.TRANSFORM_3D
			c.city.use_custom_data = true
			c.city.mesh = cube
			c.city.instance_count = BUILDINGS
			_many(c.node, c.city)
		elif place == Places.CANYON:
			var ground := MeshInstance3D.new()
			ground.mesh = _meshes[key][2]
			ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ground.custom_aabb = AABB(Vector3(-240, -90, -L - 30), Vector3(480, 240, L + 60))
			var gm := rock.duplicate() as ShaderMaterial
			ground.material_override = gm
			c.node.add_child(ground)
			c.mats.append(gm)
			c.city = MultiMesh.new()
			c.city.transform_format = MultiMesh.TRANSFORM_3D
			c.city.use_custom_data = true
			c.city.mesh = pine
			c.city.instance_count = PINES
			c.city.custom_aabb = ground.custom_aabb
			var mmi := _many(c.node, c.city)
			var tm := (pine.surface_get_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
			mmi.material_override = tm
			c.mats.append(tm)
		c.road_shape = ConcavePolygonShape3D.new()
		c.wall_shape = ConcavePolygonShape3D.new()
		c.wall_shape.backface_collision = true
		_body(c.node, c.road_shape, LAYER_ROAD, asphalt)
		_body(c.node, c.wall_shape, LAYER_WALL, concrete)
		c.gantry = Node3D.new()
		var g := MeshInstance3D.new()
		g.mesh = _meshes[key][1]
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.gantry.add_child(g)
		c.node.add_child(c.gantry)
		var prev: Stretch = null if stretches.is_empty() else stretches.back()
		stretches.append(c)
		_place(c, prev)


func _many(parent: Node3D, mm: MultiMesh) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


## The bay under the bridge: one big sheet that stays under the player.
func _sea(tex: Texture2D) -> void:
	water = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2800, 2800)
	plane.subdivide_width = 6
	plane.subdivide_depth = 6
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("noise", tex)
	plane.material = m
	water.mesh = plane
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	water.position.y = SEA
	add_child(water)


func _body(parent: Node3D, shape: Shape3D, layer: int, mat: PhysicsMaterial) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	b.physics_material_override = mat
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	parent.add_child(b)


## Lays a stretch after `prev`, choosing how the road bends next.
func _place(c: Stretch, prev: Stretch) -> void:
	if prev == null:
		c.idx = -BEHIND
		c.s0 = -BEHIND * L
		c.pos = Vector3(0, 0, BEHIND * L)
		c.th = 0.0
		c.k0 = 0.0
		c.g0 = 0.0
	else:
		c.idx = prev.idx + 1
		c.s0 = prev.s0 + L
		var e := prev.local(L, 0.0)
		c.pos = prev.pos + Vector3(e.x * cos(prev.th) - e.z * sin(prev.th), e.y, e.x * sin(prev.th) + e.z * cos(prev.th))
		c.th = prev.th + atan(prev.slope_x(L))
		c.k0 = prev.k1
		c.g0 = prev.g1
	hold_k -= 1
	if hold_k <= 0:
		var hold: Array = look["hold"]
		hold_k = rng.randi_range(hold[0], hold[1])
		var strength := 0.0 if rng.randf() < 0.22 else 1.0 / rng.randf_range(look["tight"], look["open"])
		# Curves tend back towards the first heading, so the road never crosses itself.
		var turn := 1.0 if rng.randf() < 0.5 - c.th * 0.9 else -1.0
		target_k = strength * turn
	hold_g -= 1
	if hold_g <= 0:
		hold_g = rng.randi_range(3, 6)
		target_g = 0.0 if rng.randf() < 0.3 else rng.randf_range(-1.0, 1.0) * float(look["grade"])
		# Over water the deck stays near one height.
		if place == Places.BRIDGE and (c.pos.y - water_y) * target_g > 0.0:
			target_g = -target_g
	c.k1 = move_toward(c.k0, target_k, look["twist"])
	c.g1 = move_toward(c.g0, target_g, look["climb"])
	c.node.position = c.pos
	c.node.rotation = Vector3(0, -c.th, 0)
	for m in c.mats:
		m.set_shader_parameter("bend", Vector4(c.k0, c.k1, c.g0, c.g1))
	c.mats[1].set_shader_parameter("strip_on", 1.0 if posmod(c.idx, 9) < 6 or place == Places.TUNNEL else 0.15)
	_surfaces(c)
	var g := posmod(c.idx, 7) == 4
	var at_s := 50.0
	match place:
		Places.CITY:
			_city(c)
		Places.CANYON:
			_pines(c)
			g = posmod(c.idx, 11) == 4
			# The land is worked out from the distance along the road, repeating every 20 km.
			for i in range(3, c.mats.size()):
				c.mats[i].set_shader_parameter("from_s", float(posmod(c.idx, 256)) * L)
		Places.BRIDGE:
			# A tower stands at the start of every sixth stretch, where the cables peak.
			g = posmod(c.idx, 6) == 0
			at_s = 0.0
			for i in [1, 2]:
				c.mats[i].set_shader_parameter("span", float(posmod(c.idx, 6)))
		Places.TUNNEL:
			g = posmod(c.idx, 4) == 2
	c.gantry.visible = g
	if g:
		var p := c.local(at_s, 0.0)
		c.gantry.position = p
		c.gantry.rotation = Vector3(0, -atan(c.slope_x(at_s)), 0)


func _surfaces(c: Stretch) -> void:
	var road := PackedVector3Array()
	var a_l := c.local(0.0, wall_l - 0.5)
	var a_r := c.local(0.0, wall_r + 0.6)
	for i in range(1, SEG + 1):
		var s := L * i / SEG
		var b_l := c.local(s, wall_l - 0.5)
		var b_r := c.local(s, wall_r + 0.6)
		road.append_array([a_l, b_l, b_r, a_l, b_r, a_r])
		a_l = b_l
		a_r = b_r
	c.road_shape.set_faces(road)
	# The walls run on past both ends of the stretch, easing away from the road as they go. That
	# hides each section's bare end behind its neighbour, so a car sliding along never catches it.
	var wall := PackedVector3Array()
	var lo := Vector3(0, -0.6, 0)
	var hi := Vector3(0, 5.0, 0)
	var w_l := c.local(-TUCK, wall_l - 0.3)
	var w_r := c.local(-TUCK, wall_r + 0.3)
	for i in range(0, SEG + 2):
		var last := i > SEG
		var s := L * i / SEG if not last else L + TUCK
		var out := 0.3 if last else 0.0
		var x_l := c.local(s, wall_l - out)
		var x_r := c.local(s, wall_r + out)
		wall.append_array([w_l + lo, x_l + hi, x_l + lo, w_l + lo, w_l + hi, x_l + hi])
		wall.append_array([w_r + lo, x_r + lo, x_r + hi, w_r + lo, x_r + hi, w_r + hi])
		w_l = x_l
		w_r = x_r
	c.wall_shape.set_faces(wall)


func _city(c: Stretch) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(c.idx * 7919 + 17)
	for i in BUILDINGS:
		var side := 1.0 if i % 2 == 0 else -1.0
		var row := i % 13
		var near := row < 7
		var w := r.randf_range(12.0, 24.0) if near else r.randf_range(22.0, 44.0)
		var d := r.randf_range(12.0, 24.0) if near else r.randf_range(22.0, 44.0)
		var tall := r.randf()
		var h := lerpf(12.0, 52.0, tall * tall) if near else lerpf(50.0, 190.0, tall * tall)
		var off := r.randf_range(26.0, 74.0) if near else r.randf_range(95.0, 260.0)
		var u := (half + 2.6 + off + w * 0.5) if side > 0.0 else (-half * 3.0 - 6.0 - off - w * 0.5)
		var z := -r.randf_range(0.0, L)
		var below := 16.0
		var t := Transform3D(Basis.from_scale(Vector3(w, h + below, d)), Vector3(u, (h - below) * 0.5, z))
		c.city.set_instance_transform(i, t)
		c.city.set_instance_custom_data(i, Color(r.randf(), w, h + below, d))


## Firs on the slopes: where along, how far out, how tall. The shader stands them on the ground.
func _pines(c: Stretch) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(c.idx * 7919 + 17)
	for i in PINES:
		var side := 1.0 if i % 2 == 0 else -1.0
		var d := 5.0 + pow(r.randf(), 1.7) * 105.0
		c.city.set_instance_transform(i, Transform3D.IDENTITY)
		c.city.set_instance_custom_data(i, Color(side * d, r.randf_range(0.0, L), r.randf_range(5.5, 12.5), r.randf()))


func _process(delta: float) -> void:
	if water:
		var eye := get_viewport().get_camera_3d()
		if eye:
			var p := eye.global_position
			water.global_position = Vector3(p.x, water_y + SEA, p.z)
	flow += delta * 31.0
	var whole := floorf(flow / L)
	var rest := flow - whole * L
	for c in stretches:
		var f := Vector3(fposmod(whole, 4096.0), rest, fposmod(float(c.idx), 4096.0))
		c.mats[1].set_shader_parameter("flow", f)
		c.mats[2].set_shader_parameter("flow", f)


## Keeps the road laid out ahead of the player.
func advance(player_s: float) -> void:
	while player_s > stretches[BEHIND + 1].s0:
		var c: Stretch = stretches.pop_front()
		_place(c, stretches.back())
		stretches.append(c)


## Where the built road starts, behind the player.
func first() -> float:
	return stretches[0].s0


## Floating origin: moves everything by -offset.
func shift(offset: Vector3) -> void:
	for c in stretches:
		c.pos -= offset
		c.node.position = c.pos
	water_y -= offset.y


func at(s: float) -> Stretch:
	return stretches[clampi(int(floor(s / L)) - stretches[0].idx, 0, COUNT - 1)]


## World position of road coordinates.
func point(s: float, u: float) -> Vector3:
	var c := at(s)
	var p := c.local(s - c.s0, u)
	var cs := cos(c.th)
	var sn := sin(c.th)
	return Vector3(c.pos.x + p.x * cs - p.z * sn, c.pos.y + p.y, c.pos.z + p.x * sn + p.z * cs)


func heading(s: float) -> float:
	var c := at(s)
	return c.th + atan(c.slope_x(s - c.s0))


func curvature(s: float) -> float:
	var c := at(s)
	return lerpf(c.k0, c.k1, clampf((s - c.s0) / L, 0.0, 1.0))


func grade(s: float) -> float:
	var c := at(s)
	return lerpf(c.g0, c.g1, clampf((s - c.s0) / L, 0.0, 1.0))


static func forward(h: float) -> Vector3:
	return Vector3(sin(h), 0, -cos(h))


## Pose on the road: -Z along it, Y up.
func frame(s: float, u: float) -> Transform3D:
	var h := heading(s)
	var g := grade(s)
	var f := Vector3(sin(h), g, -cos(h)).normalized()
	var r := Vector3(cos(h), 0, sin(h))
	return Transform3D(Basis(r, r.cross(f), -f), point(s, u))


## Finds road coordinates of a world point near `hint`; results land in the pr_ members.
func project(p: Vector3, hint: float) -> void:
	var c := at(hint)
	var s := 0.0
	var u := 0.0
	for _try in 3:
		var d := p - c.pos
		var cs := cos(c.th)
		var sn := sin(c.th)
		var lx := d.x * cs + d.z * sn
		var lz := -d.x * sn + d.z * cs
		s = -lz
		for _i in 2:
			var xp := c.slope_x(s)
			var q := c.local(s, 0.0)
			var ex := lx - q.x
			var ef := -lz - s
			var n := 1.0 + xp * xp
			s += (ef + xp * ex) / n
			u = (ex - xp * ef) / sqrt(n)
		var i := c.idx - stretches[0].idx
		if s < 0.0 and i > 0:
			c = stretches[i - 1]
		elif s > L and i < COUNT - 1:
			c = stretches[i + 1]
		else:
			break
	pr_s = c.s0 + s
	pr_u = u
	pr_heading = c.th + atan(c.slope_x(s))
	var t := clampf(s / L, 0.0, 1.0)
	pr_k = lerpf(c.k0, c.k1, t)
	pr_g = lerpf(c.g0, c.g1, t)
	pr_y = c.pos.y + s * (c.g0 + 0.5 * (c.g1 - c.g0) / L * s)


## Hands the shaders the road's frame at a point, for light on the cars.
func publish(s: float, clock: float) -> void:
	RenderingServer.global_shader_parameter_set("road_o", point(s, 0.0))
	RenderingServer.global_shader_parameter_set("road_f", forward(heading(s)))
	RenderingServer.global_shader_parameter_set("road_par", Vector4(fposmod(s, 80.0), curvature(s), 1.0, clock))


static func lane_u(lane: int) -> float:
	return -half + LANE_W * (lane + 0.5)


static func lane_of(u: float) -> int:
	return clampi(int(floor((u + half) / LANE_W)), 0, lanes - 1)
