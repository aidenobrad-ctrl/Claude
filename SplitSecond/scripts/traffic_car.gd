class_name TrafficCar
extends RigidBody3D
## One car in traffic. It keeps to one lane. Its velocity is steered along that lane; the body is
## a real rigid body throughout, so a crash trades real momentum with the player's car, and
## a hard enough hit cuts it loose to gravity, friction and the walls.

enum { CRUISE, LOOSE }

const KINDS := {
	"halden-linea": {"mass": 1450.0, "paint": true},
	"aurelle-pico": {"mass": 1060.0, "paint": true},
	"nordvik-kyst-sport": {"mass": 1780.0, "paint": true},
	"nordvik-varg": {"mass": 2050.0, "paint": true},
	"ironbark-ridgeback": {"mass": 2150.0, "paint": true},
	"stallworth-prairie": {"mass": 2300.0, "paint": true},
	"stallworth-courier": {"mass": 2350.0, "paint": false},
	"ironbark-hauler": {"mass": 5200.0, "paint": false, "truck": true},
}
const COLORS: Array[Color] = [
	Color("d9dcdf"), Color("aeb4ba"), Color("6d737a"), Color("2a2d32"), Color("101114"), Color("8c1f22"),
	Color("23406e"), Color("b9b2a4"), Color("5a6f86"), Color("7a4a2c"), Color("e4e6e8"), Color("3c4248"),
]

var kind := ""
var truck := false
var half_w := 0.9
var half_l := 2.3
var z_mid := 0.0
var active := false
var state := CRUISE
var lane := 0
var place := 0                    # where it stands in Traffic.cars
var slot := 0                     # which quarter of the ticks it is stepped on
var s := 0.0
var u := 0.0
var v := 30.0
var v_want := 30.0
var lane_off := 0.0
var acc := 0.0
var braking := false
var blink_on := false
var age := 0.0
var mat: ShaderMaterial
var fx: ShaderMaterial
var dents: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var dent_n := 0
var cmd_v := Vector3.ZERO
var spin := 0.0
var wheel_r := 0.33
var fading := 0.0                 # above 0 a wreck is on its way out
var gone := false

# How closely the player passed it, kept by the run.
var side_gap := 99.0
var overlapped := false
var passed := false
var touched := false


func setup(car: String) -> void:
	kind = car
	var k: Dictionary = KINDS[car]
	var m: Dictionary = CarMeta.CARS[car]
	truck = k.get("truck", false)
	mass = k["mass"]
	half_w = float(m["width"]) * 0.5
	half_l = float(m["length"]) * 0.5
	z_mid = (float(m["z_front"]) + float(m["z_rear"])) * 0.5
	wheel_r = m["wheel_r"]
	var h := float(m["height"])
	gravity_scale = 0.0
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, h * (0.40 if not truck else 0.36), z_mid * 0.5)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.42
	pm.bounce = 0.12
	physics_material_override = pm
	var clear := float(m["clearance"])
	var belt := minf(float(m["hood_y"]), h * 0.72) if not truck else h
	var low := CollisionShape3D.new()
	# Corners cut back at an angle, so a shallow touch slides off instead of catching.
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var hw := half_w - 0.025
	var hl := half_l - 0.025
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for y: float in [clear, belt]:
				pts.append(Vector3(sx * (hw - 0.26), y, z_mid + sz * hl))
				pts.append(Vector3(sx * hw, y, z_mid + sz * (hl - 0.70)))
	hull.points = pts
	low.shape = hull
	add_child(low)
	if not truck:
		var top := CollisionShape3D.new()
		var t := BoxShape3D.new()
		t.size = Vector3(half_w * 1.6, h - belt, half_l * 1.1)
		top.shape = t
		top.position = Vector3(0, (h + belt) * 0.5, z_mid + 0.25)
		add_child(top)
	var mi := MeshInstance3D.new()
	mi.mesh = CarVisual.parts(car)["Body"]["mesh"]
	mat = CarVisual.paint_material(car, COLORS[0])
	mat.set_shader_parameter("metal", 0.35)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	fx = ShaderMaterial.new()
	fx.shader = load("res://shaders/car_fx.gdshader")
	var f := MeshInstance3D.new()
	f.mesh = CarVisual.fx_mesh(car, "all")
	f.material_override = fx
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f)
	retire()


func retire() -> void:
	active = false
	gone = false
	if fading > 0.0:
		fading = 0.0
		CarVisual.ghostly(mat, false)
	visible = false
	freeze = true
	collision_layer = 0
	collision_mask = 0
	process_mode = Node.PROCESS_MODE_DISABLED


func launch(road: Road, at_s: float, in_lane: int, speed: float, rng: RandomNumberGenerator) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	active = true
	visible = true
	state = CRUISE
	lane = in_lane
	s = at_s
	lane_off = rng.randf_range(-0.22, 0.22)
	u = Road.lane_u(lane) + lane_off
	v = speed
	v_want = speed
	slot = rng.randi() % 4
	acc = 0.0
	age = 0.0
	side_gap = 99.0
	overlapped = false
	passed = false
	touched = false
	blink_on = false
	braking = false
	dent_n = 0
	dents = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	mat.set_shader_parameter("dent", dents)
	mat.set_shader_parameter("blink", 0.0)
	mat.set_shader_parameter("brake", 0.0)
	fx.set_shader_parameter("blink", 0.0)
	fx.set_shader_parameter("brake", 0.0)
	fx.set_shader_parameter("ground", 1.0)
	fx.set_shader_parameter("reveal", 0.0)
	if KINDS[kind]["paint"]:
		mat.set_shader_parameter("paint", COLORS[rng.randi() % COLORS.size()])
	gravity_scale = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	freeze = false
	collision_layer = 8
	collision_mask = 4 | 8
	global_transform = road.frame(s, u)
	cmd_v = -global_transform.basis.z * v
	linear_velocity = cmd_v
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


## Steers the body along its lane. Called 30 times a second.
func drive(road: Road, dt: float) -> void:
	v = maxf(0.0, v + acc * dt)
	s += v * dt
	var ahead := 0.10
	var goal := road.frame(s + v * ahead, u)
	var here := global_transform
	cmd_v = (goal.origin - here.origin) / ahead
	if cmd_v.length() > v + 12.0:
		cmd_v = cmd_v.normalized() * (v + 12.0)
	linear_velocity = cmd_v
	var q := (goal.basis * here.basis.inverse()).get_rotation_quaternion()
	var angle := q.get_angle()
	if angle > PI:
		angle -= TAU
	angular_velocity = q.get_axis() * angle * 8.0 if absf(angle) > 0.0004 else Vector3.ZERO


func lights(dt: float, player_near: bool) -> void:
	age += dt
	if state == LOOSE:
		# Hazards on; then the wreck clears off the road so it never blocks a lane for good.
		var on := fposmod(age, 0.72) < 0.40
		if on != blink_on:
			blink_on = on
			mat.set_shader_parameter("blink", 2.0 if on else 0.0)
			fx.set_shader_parameter("blink", 2.0 if on else 0.0)
		if fading > 0.0:
			fading += dt / 0.8
			mat.set_shader_parameter("ghost", maxf(0.0, 1.0 - fading))
			fx.set_shader_parameter("reveal", maxf(0.0, 1.0 - fading))
			gone = fading >= 1.0
		elif age > 6.0 or (age > 3.2 and linear_velocity.length() < 4.0):
			fading = 0.01
			collision_layer = 0
			collision_mask = 1 | 2
			CarVisual.ghostly(mat, true, 1.0)
		return
	if age < 1.2:
		fx.set_shader_parameter("reveal", minf(1.0, age))
	var b := acc < -1.6
	if b != braking:
		braking = b
		mat.set_shader_parameter("brake", 1.0 if b else 0.0)
		fx.set_shader_parameter("brake", 1.0 if b else 0.0)
	if player_near:
		spin = fposmod(spin - v / wheel_r * dt, TAU)
		mat.set_shader_parameter("spin", spin)


## The driver loses it: from here on the car is just mass and friction.
func cut_loose() -> void:
	if state == LOOSE:
		return
	state = LOOSE
	age = 0.0
	acc = 0.0
	mat.set_shader_parameter("brake", 0.0)
	fx.set_shader_parameter("brake", 0.0)
	fx.set_shader_parameter("ground", 0.0)
	gravity_scale = 1.0
	linear_damp = 0.05
	angular_damp = 0.25
	collision_mask = 1 | 2 | 4 | 8


func add_dent(world_point: Vector3, depth: float) -> void:
	var p := global_transform.affine_inverse() * world_point
	p.x = clampf(p.x, -half_w, half_w)
	p.z = clampf(p.z, z_mid - half_l, z_mid + half_l)
	p.y = clampf(p.y, 0.3, 1.1)
	dents[dent_n % 4] = Vector4(p.x, p.y, p.z, clampf(depth, 0.05, 0.42))
	dent_n += 1
	mat.set_shader_parameter("dent", dents)
