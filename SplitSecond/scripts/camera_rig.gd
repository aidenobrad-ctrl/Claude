class_name CameraRig
extends Camera3D
## Three cameras. All smoothing runs on real time, not game time, so the view stays fluid
## while bullet time slows the world.

enum { CHASE, HOOD, BUMPER }
const NAMES: Array[String] = ["CHASE CAM", "HOOD CAM", "BUMPER CAM"]

var car: PlayerCar
var mode := CHASE
var trauma := 0.0
var focus := 0.0                  # 0..1, how deep into bullet time
var crash := 0.0                  # 0..1, crash view
var crash_yaw := 0.0
var yaw := 0.0
var pitch := 0.0
var sway := 0.0
var lift := 0.0
var back := 0.0
var bank := 0.0
var view := 70.0
var clock := 0.0
var g_lag := 0.0
var settled := false
var noise := FastNoiseLite.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.08
	far = 1500.0
	noise.frequency = 1.0
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	process_priority = 10


func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


func cycle() -> String:
	mode = (mode + 1) % 3
	settled = false
	return NAMES[mode]


func ease_to(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


func _process(delta: float) -> void:
	if car == null:
		return
	var dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	clock += dt
	trauma = maxf(0.0, trauma - dt * 1.5)
	var t := car.get_global_transform_interpolated()
	var v := car.linear_velocity
	var flat := Vector3(v.x, 0, v.z)
	var fast := clampf(flat.length() / 85.0, 0.0, 1.15)
	var m: Dictionary = car.meta
	var heading := -t.basis.z
	var car_yaw := atan2(heading.x, -heading.z)
	g_lag = lerpf(g_lag, car.lat_g, ease_to(5.0, dt))

	if mode == CHASE or crash > 0.01:
		# Look where the car is going, not just where it points, so slides read as slides.
		var aim := car_yaw
		if flat.length() > 6.0:
			aim = lerp_angle(car_yaw, atan2(flat.x, -flat.z), 0.62)
		var slope := asin(clampf(car.road.pr_g, -0.2, 0.2)) if car.road else 0.0
		if not settled:
			yaw = aim
			pitch = slope
			back = 0.0
			settled = true
		yaw = lerp_angle(yaw, aim, ease_to(9.0, dt))
		pitch = lerpf(pitch, slope, ease_to(5.0, dt))
		sway = lerpf(sway, -g_lag * 0.34, ease_to(4.5, dt))
		lift = lerpf(lift, -car.long_g * 0.05, ease_to(5.0, dt))
		back = lerpf(back, clampf(car.long_g, -1.2, 1.2) * 0.34, ease_to(3.2, dt))
		bank = lerpf(bank, -g_lag * 0.022, ease_to(4.0, dt))
		var length := float(m["length"])
		var dist := length * 0.5 + 3.05 + fast * 0.55 + back - focus * 0.75
		var high := 1.62 + float(m["height"]) * 0.28 - fast * 0.12 + lift - focus * 0.28
		var look_yaw := yaw + crash * crash_yaw
		dist += crash * 1.6
		high += crash * 0.5
		var f := Vector3(sin(look_yaw) * cos(pitch), sin(pitch), -cos(look_yaw) * cos(pitch))
		var r := Vector3(cos(look_yaw), 0, sin(look_yaw))
		var centre := t.origin + Vector3(0, float(m["height"]) * 0.5, 0)
		var pos := centre - f * dist + Vector3.UP * (high - float(m["height"]) * 0.5) + r * sway
		pos.y = maxf(pos.y, (car.road.pr_y if car.road else 0.0) + 0.45)
		var target := centre + f * lerpf(7.5, 0.0, crash) + Vector3.UP * 0.30 + r * sway * 0.35
		look_at_from_position(pos, target, Vector3.UP.rotated(f, bank))
		view = lerpf(view, lerpf(60.0, 87.0, pow(minf(fast, 1.0), 1.25)) - focus * 9.0 - crash * 10.0 + clampf(car.long_g, 0.0, 1.0) * 2.5, ease_to(5.0, dt))
	else:
		var p := Vector3(0, float(m["hood_y"]) + 0.27, float(m["cowl_z"]) - 0.02)
		if mode == BUMPER:
			p = Vector3(0, 0.50, float(m["z_front"]) - 0.10)
		var b := t.basis
		var ahead := -b.z
		var tilt := -g_lag * 0.012
		global_transform = Transform3D(b.rotated(ahead, tilt).orthonormalized(), t * p)
		rotate_object_local(Vector3.RIGHT, -0.045 if mode == HOOD else 0.0)
		view = lerpf(view, lerpf(66.0, 94.0 if mode == BUMPER else 88.0, minf(fast, 1.0)) - focus * 8.0, ease_to(6.0, dt))
	fov = view
	# Shake: impacts, plus a fine buzz that comes in above 200 km/h.
	var amp := trauma * trauma + maxf(0.0, fast - 0.62) * 0.030 * (1.0 - focus)
	if amp > 0.0005:
		var q := clock * 26.0
		h_offset = noise.get_noise_2d(q, 3.0) * amp * 0.55
		v_offset = noise.get_noise_2d(q, 17.0) * amp * 0.45
		rotate_object_local(Vector3.BACK, noise.get_noise_2d(q, 31.0) * amp * 0.10)
	else:
		h_offset = 0.0
		v_offset = 0.0
