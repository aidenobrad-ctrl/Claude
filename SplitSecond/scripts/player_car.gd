class_name PlayerCar
extends RigidBody3D
## The player's car: a rigid body on four ray-cast struts, stepped at 120 Hz.
##
## Each tick, per wheel: spring, damper and anti-roll bar give the load; the tyre turns slip
## (both along and across) into force on a Pacejka-style curve that peaks and then falls away;
## the wheel's own spin is integrated implicitly, so it is stable at any speed. Engine torque
## runs through a six-speed gearbox with a turbo that takes time to spool. Weight transfer,
## body roll, squat, dive and slides all come out of those forces.

signal shifted(up: bool, revs: float)
signal blow_off(strength: float)
signal hit(dv: float, other: Node, direction: Vector3)

const MOUNT := 0.34               # strut top above the hub
const DROOP := 0.10
const BUMP := 0.075               # travel before the bump stop
const SLIP_X := 0.095             # slip ratio at peak grip
const SLIP_Y := 0.092             # slip angle (tan) at peak grip
const SIDE := 1.9                # cornering grip over what the same tyres have in a straight line
const PAC_B := 1.885
const PAC_C := 1.45
const MIN_V := 5.0
const STEER_LOCK := 0.60
const TAIL := 0.26                # rad the tail steps out under full power in a full-grip corner
const AIR := 1.2
const G := 9.81

# Driver inputs.
var in_steer := 0.0
var in_gas := 0.0
var in_brake := 0.0
var in_hand := false
var assist := true
var sensitivity := 1.0
var cushion := true               # lane assist also softens running into a barrier

# Where it is on the road.
var road: Road
var road_s := 0.0
var road_u := 0.0
var road_heading := 0.0
var odometer := 0.0

# Readouts.
var speed := 0.0                  # m/s along the car
var rpm := 900.0
var gear := 0                     # 0..5, -1 reverse
var boost := 0.0                  # 0..1
var psi := 0.0
var redline := 7000.0
var throttle := 0.0
var steer_angle := 0.0
var slide := 0.0                  # 0..1, how hard the tyres are sliding
var slip_angle := 0.0             # body slip, rad
var lat_g := 0.0
var long_g := 0.0
var drifting := 0.0
var grounded := 0
var ghost := false                # passes through traffic for a moment after a restart
var daze := 0.0                   # 1 right after a hard hit: less grip, no driver aids
var squeal := 0.0                 # 0..1, tyres working near their limit
var braking := false

var spec := {}
var visual: CarVisual
var meta := {}
var rays: Array[RayCast3D] = []
var ratios := PackedFloat64Array()
var wheel_r := 0.33
var base_len := 2.6
var cg_y := 0.46
var omega := PackedFloat64Array([0, 0, 0, 0])
var comp := PackedFloat64Array([0, 0, 0, 0])
var load_n := PackedFloat64Array([0, 0, 0, 0])
var side_n := PackedFloat64Array([0, 0, 0, 0])
var static_n := PackedFloat64Array([0, 0, 0, 0])
var spring := PackedFloat64Array([0, 0])
var damper := PackedFloat64Array([0, 0])
var arb := PackedFloat64Array([0, 0])
var steer_s := 0.0
var shift_t := 0.0
var reverse_t := 0.0
var izz := 2000.0
var com_z := 0.0
var last_vel := Vector3.ZERO
var last_force := Vector3.ZERO
var have_last := false
var hit_cool := 0.0
var grip_scale := 1.0
var side_grip := 1.0
var nose_load := 1.0              # weight on the front tyres, 1 = cruising
var rear_drive := 0.0             # how much of the rear tyres' grip the engine is asking for
var tail_room := 0.0              # 0..1, how far traction control lets the rear tyres spin in a turn


func setup(car: String, levels: Dictionary, r: Road) -> void:
	road = r
	spec = Catalog.tuned(car, levels)
	meta = CarMeta.CARS[car]
	redline = spec["redline"]
	wheel_r = meta["wheel_r"]
	base_len = meta["wheelbase"]
	cg_y = spec["cg"]
	mass = spec["mass"]
	set_ghost(false)
	contact_monitor = true
	max_contacts_reported = 6
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.28
	pm.bounce = 0.08
	physics_material_override = pm
	var length := float(meta["length"])
	var width := float(meta["width"])
	var front := float(spec["front_weight"])
	com_z = base_len * (0.5 - front)   # +Z is the tail; a front-heavy car's centre moves forward
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, cg_y, com_z)
	izz = mass * (length * length + width * width) / 12.0 * 0.95
	inertia = Vector3(mass * (length * length + 1.1) / 12.0 * 0.9, izz, mass * (width * width + 1.3) / 12.0 * 1.05)
	_shapes(length, width)
	visual = CarVisual.new()
	add_child(visual)
	for i in 4:
		var p: Vector3 = CarVisual.parts(car)[CarVisual.WHEEL_NODES[i]]["pos"]
		var ray := RayCast3D.new()
		ray.position = Vector3(p.x, wheel_r + MOUNT, p.z)
		ray.target_position = Vector3(0, -(MOUNT + wheel_r + DROOP), 0)
		ray.collision_mask = Road.LAYER_ROAD
		ray.enabled = false       # cast by hand, in step with the forces
		add_child(ray)
		rays.append(ray)
		static_n[i] = mass * G * 0.5 * (front if i < 2 else 1.0 - front)
	for a in 2:
		var m := static_n[a * 2] / G
		var f := 1.50 if a == 0 else 1.60
		# Soft enough to roll and dive, plus what it takes to carry the downforce at speed.
		spring[a] = m * pow(TAU * f, 2.0) + 0.5 * AIR * float(spec["cla"]) * 6400.0 * 0.25 / 0.055
		damper[a] = 2.0 * 0.58 * sqrt(spring[a] * m)
		arb[a] = spring[a] * (0.24 if a == 0 else 0.12)
	ratios.resize(6)
	var v1 := float(spec["v1"])
	var v6 := float(spec["v6"])
	for i in 6:
		var t := i / 5.0
		var v := v1 * pow(v6 / v1, pow(t, 0.88))
		ratios[i] = redline * TAU / 60.0 * wheel_r / v


func _shapes(length: float, width: float) -> void:
	var clear := float(meta["clearance"]) + 0.06
	var belt := float(meta["hood_y"])
	var mid := (float(meta["z_front"]) + float(meta["z_rear"])) * 0.5
	var low := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var hw := width * 0.5 - 0.02
	var hl := length * 0.5 - 0.03
	var pts := PackedVector3Array()
	# A wedge-nosed hull with clipped corners, so a glancing touch slides off.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var nose := sz < 0.0
			for y: float in [clear, belt - (0.24 if nose else 0.05)]:
				pts.append(Vector3(sx * (hw - (0.36 if nose else 0.22)), y, mid + sz * hl))
				pts.append(Vector3(sx * hw, y, mid + sz * (hl - (0.95 if nose else 0.45))))
		pts.append(Vector3(sx * (hw - 0.04), belt, mid - hl * 0.25))
	hull.points = pts
	low.shape = hull
	add_child(low)
	var top := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var roof := float(meta["height"])
	box.size = Vector3(width * 0.66, maxf(roof - belt, 0.2), length * 0.34)
	top.shape = box
	top.position = Vector3(0, (roof + belt) * 0.5, mid + 0.15)
	add_child(top)


## A ghost still drives on the road and against the barriers, but traffic goes through it.
func set_ghost(on: bool) -> void:
	ghost = on
	collision_layer = 0 if on else 4
	collision_mask = 1 | 2 | (0 if on else 8)
	if visual:
		visual.set_ghost(on)


## Puts the car on the road, rolling.
func place(s: float, u: float, v: float) -> void:
	var f := road.frame(s, u)
	global_transform = f
	linear_velocity = -f.basis.z * v
	angular_velocity = Vector3.ZERO
	road_s = s
	road_u = u
	road_heading = road.heading(s)
	have_last = false
	daze = 0.0
	drifting = 0.0
	steer_s = 0.0
	steer_angle = 0.0
	for i in 4:
		omega[i] = v / wheel_r
	speed = v
	gear = 0
	while gear < 5 and v * ratios[gear] / wheel_r * 60.0 / TAU > redline * 0.80:
		gear += 1
	reset_physics_interpolation()


static func torque_shape(x: float, peak: float) -> float:
	if x < peak:
		var a := (x - peak) / (peak + 0.35)
		return 1.0 - a * a * 0.9
	var b := (x - peak) / (1.0 - peak)
	return maxf(0.0, 1.0 - b * b * 0.24)


static func pacejka(s: float) -> float:
	return sin(PAC_C * atan(PAC_B * s))


func _physics_process(dt: float) -> void:
	if road == null or dt <= 0.0:
		return
	var xf := global_transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var vel := linear_velocity
	var w := angular_velocity
	_detect_hit(vel, dt)

	road.project(xf.origin, road_s)
	odometer += maxf(0.0, road.pr_s - road_s)
	road_s = road.pr_s
	road_u = road.pr_u
	road_heading = road.pr_heading
	var r_fwd := Road.forward(road_heading)
	var r_right := Vector3(-r_fwd.z, 0, r_fwd.x)

	speed = vel.dot(fwd)
	var v_side := vel.dot(right)
	var v_abs := absf(speed)
	var yaw_r := -w.dot(up)       # positive turning right
	slip_angle = atan2(v_side, maxf(v_abs, 3.0))
	var down := 0.5 * AIR * float(spec["cla"]) * speed * speed
	daze = maxf(0.0, daze - dt / 1.1)
	grip_scale = 1.0 - 0.18 * daze
	var mu := float(spec["mu"]) * grip_scale
	# Far more bite sideways than a real tyre has, so the car darts through gaps. The player's
	# steering strength scales it. A handbrake slide goes back towards real grip, or it would
	# not slide.
	side_grip = lerpf(SIDE * clampf(sensitivity, 0.5, 1.6), 1.15, clampf(drifting, 0.0, 1.0))
	var a_grip := mu * side_grip * (G + down / mass)

	_steer(dt, vel, r_right, xf, yaw_r, a_grip, w)
	var drive := _drivetrain(dt)

	# Suspension: compressions first, since the anti-roll bars need both sides.
	grounded = 0
	var touching := [false, false, false, false]
	for i in 4:
		var ray := rays[i]
		ray.force_raycast_update()
		if ray.is_colliding():
			touching[i] = true
			grounded += 1
			var top := xf * ray.position
			comp[i] = MOUNT + wheel_r - top.distance_to(ray.get_collision_point())
		else:
			comp[i] = -DROOP

	var total := Vector3.ZERO
	var com := xf * center_of_mass
	var awd := float(spec["awd"])
	var slip_peak := 0.0
	var rear_push := 0.0
	var rear_room := 0.0
	# Stopped with nobody on the gas, the brakes hold it, or it would roll away down a hill.
	var parked := v_abs < 1.5 and in_gas < 0.05 and gear >= 0
	var foot := 0.0 if gear < 0 else (maxf(in_brake, 0.35) if parked else in_brake)    # in reverse the pedal is the gas
	var brake_force := float(spec["brake"]) * mass * G * foot
	for i in 4:
		var axle := 0 if i < 2 else 1
		var share := (awd if axle == 0 else 1.0 - awd) * 0.5
		if not touching[i]:
			load_n[i] = 0.0
			side_n[i] = 0.0
			omega[i] += (drive * share - omega[i] * 0.4) / 3.0 * dt
			continue
		var ray := rays[i]
		var p := ray.get_collision_point()
		var n := ray.get_collision_normal()
		if n.dot(up) < 0.2:
			n = up
		var pv := vel + w.cross(p - com)
		var f := static_n[i] + spring[axle] * comp[i] - damper[axle] * pv.dot(n)
		f += arb[axle] * (comp[i] - comp[i ^ 1])
		if comp[i] > BUMP:
			f += spring[axle] * 6.0 * (comp[i] - BUMP)
		f = clampf(f, 0.0, static_n[i] * 6.0)
		load_n[i] = f

		var ang := steer_angle if i < 2 else 0.0
		var wf := fwd * cos(ang) + right * sin(ang)
		var wr := wf.cross(n).normalized()
		wf = n.cross(wr)
		var vx := pv.dot(wf)
		var vy := pv.dot(wr)
		var base_v := maxf(absf(vx), MIN_V)
		var grip := mu * clampf(1.0 - 0.07 * (f / static_n[i] - 1.0), 0.72, 1.08) * f
		var kx := (omega[i] * wheel_r - vx) / base_v
		var sy := vy / (base_v * SLIP_Y)
		var s := sqrt(pow(kx / SLIP_X, 2.0) + sy * sy)
		slip_peak = maxf(slip_peak, s)
		var g := grip * pacejka(s) / maxf(s, 0.001) if s > 0.001 else grip * PAC_B * PAC_C

		# Torque at the hub, held under what the tyre can use (traction control and ABS).
		var room := sqrt(maxf(grip * grip - side_n[i] * side_n[i] * 0.85, grip * grip * 0.04)) * wheel_r
		var t_drive := drive * share
		t_drive = clampf(t_drive, -room, room * (1.0 + 0.9 * drifting + 0.6 * tail_room))
		var t_brake := minf(brake_force * wheel_r * (0.31 if axle == 0 else 0.19), room * 0.97)
		var locked := in_hand and axle == 1
		var inertia_w := 1.4 + (0.10 * ratios[maxi(gear, 0)] * ratios[maxi(gear, 0)] * share if share > 0.0 else 0.0)
		var a := dt / inertia_w
		var slope := g / (base_v * SLIP_X)
		if locked:
			omega[i] = 0.0
		else:
			var net := t_drive - t_brake * signf(omega[i])
			var next := (omega[i] + a * net + a * wheel_r * slope * vx) / (1.0 + a * wheel_r * wheel_r * slope)
			if t_brake > absf(t_drive) and next * omega[i] < 0.0:
				next = 0.0
			omega[i] = next
		var fx := clampf(slope * (omega[i] * wheel_r - vx), -grip, grip)
		var fy := -g * sy             # before the extra sideways grip
		var mag := sqrt(fx * fx + fy * fy)
		if mag > grip:
			fx *= grip / mag
			fy *= grip / mag
		side_n[i] = fy
		if axle == 1:
			rear_push += maxf(drive * share, 0.0) / wheel_r
			rear_room += grip
		# Tyre forces act a little above the ground, which trims roll and pitch.
		# The sideways part acts higher the stronger it is, so the car leans but never tips over.
		var push := wf * fx
		var pull := wr * fy * side_grip
		apply_force(n * f, p - xf.origin)
		apply_force(push, p + up * (cg_y * 0.06) - xf.origin)
		apply_force(pull, p + up * (cg_y * maxf(0.06, 1.0 - 1.08 / side_grip)) - xf.origin)
		total += n * f + push + pull

	var drag := -vel * vel.length() * 0.5 * AIR * float(spec["cda"])
	var rolling := -fwd * signf(speed) * minf(v_abs, 1.0) * mass * G * 0.012
	var press := -up * down if grounded > 0 else Vector3.ZERO
	apply_central_force(drag + rolling)
	apply_force(press, com - xf.origin)
	total += drag + rolling + press

	rear_drive = lerpf(rear_drive, rear_push / maxf(rear_room, 1.0), 1.0 - exp(-dt * 10.0))
	last_vel = vel
	last_force = total
	have_last = true
	var acc := total / mass + Vector3.DOWN * G
	lat_g = lerpf(lat_g, acc.dot(right) / G, 1.0 - exp(-dt * 14.0))
	long_g = lerpf(long_g, acc.dot(fwd) / G, 1.0 - exp(-dt * 14.0))
	var sl := clampf((slip_peak - 1.05) / 1.6, 0.0, 1.0) * clampf(v_abs / 8.0, 0.0, 1.0)
	slide = lerpf(slide, sl, 1.0 - exp(-dt * 18.0))
	# Tyres start to sing before they let go.
	var work := smoothstep(0.80, 0.98, absf(acc.dot(right)) / a_grip) * clampf((v_abs - 14.0) / 12.0, 0.0, 1.0) if grounded > 2 else 0.0
	squeal = lerpf(squeal, maxf(slide, work * 0.34), 1.0 - exp(-dt * 12.0))
	_dress(dt)


## Turns the driver's stick into a cornering demand, then steers the front tyres to the slip
## angle that delivers it. Because the wheels follow the direction of travel, the car
## counter-steers by itself in a slide, and full lock never pushes the tyres far past their peak.
##
## Three things make a turn feel like a turn. The nose is thrown in first: the car is asked for
## the body angle that loads the rear tyres, so it rotates hard and then takes its set. What the
## front can do depends on the weight on it, so lifting off or braking tightens the line and
## power widens it. And power through the rear wheels lets the tail out by a few degrees.
func _steer(dt: float, vel: Vector3, r_right: Vector3, xf: Transform3D, yaw_r: float, a_grip: float, w: Vector3) -> void:
	var rate := 15.0 if absf(in_steer) > absf(steer_s) or in_steer * steer_s < 0.0 else 18.0
	steer_s = move_toward(steer_s, clampf(in_steer, -1.0, 1.0), rate * dt)
	var v := maxf(speed, 0.0)
	var hand := in_hand and v > 7.0
	drifting = move_toward(drifting, 1.0 if hand or (absf(slip_angle) > 0.24 and v > 9.0) else 0.0, dt * (6.0 if hand else 1.6))
	var stick := signf(steer_s) * pow(absf(steer_s), 1.25)
	var aero := maxf(a_grip / side_grip * mass - (static_n[0] + static_n[2]) * 2.0 * float(spec["mu"]) * grip_scale, 0.0) / (float(spec["mu"]) * grip_scale)
	var nose_n := clampf((load_n[0] + load_n[1]) / (static_n[0] * 2.0 + aero * 0.5), 0.70, 1.30)
	nose_load = lerpf(nose_load, nose_n, 1.0 - exp(-dt * 16.0))
	# Full stick asks for nearly all the grip, a little less as speed rises.
	var a_max := minf(a_grip * lerpf(1.0, 0.86, clampf((v - 25.0) / 70.0, 0.0, 1.0)) * pow(nose_load, 0.65), v * v / 5.6)
	var a_dem := stick * a_max
	if assist and v > 6.0:
		# Hands off, the car settles parallel to the road; it also follows the road's bend.
		var free := 1.0 - minf(1.0, absf(in_steer) * 1.6)
		var hold := clampf(-vel.dot(r_right) * 6.0, -a_grip * 0.94, a_grip * 0.94) * free * (1.0 - drifting * 0.7) * (1.0 - daze) * clampf((v - 6.0) / 8.0, 0.0, 1.0)
		a_dem += hold + road.pr_k * v * v
		if cushion and not hand:
			# Closing on a barrier faster than there is room for: ease off before it hits hard.
			var toward := vel.dot(r_right)
			var half_w := float(meta["width"]) * 0.5
			a_dem -= maxf(0.0, toward - 1.6 - maxf(Road.wall_r - road_u - half_w, 0.0) * 3.2) * 12.0
			a_dem += maxf(0.0, -toward - 1.6 - maxf(road_u - half_w - Road.wall_l, 0.0) * 3.2) * 12.0
	a_dem = clampf(a_dem, -a_grip, a_grip)
	var x := a_dem / a_grip
	var ff := 0.366 * x / (1.0 - 0.55 * x * x)
	var want := a_dem / maxf(v, 4.0)
	var esc := 3.0
	tail_room = 0.0
	if hand:
		want = steer_s * 1.25 * clampf(1.0 - absf(slip_angle) / 0.75, 0.0, 1.0)
	elif v > 8.0:
		# The body angle this corner needs, plus what power adds.
		var arm := base_len * float(spec["front_weight"])
		var push := clampf(rear_drive * 1.4 - 0.35, 0.0, 1.0) * TAIL * x * absf(x)
		var set_to := yaw_r * arm / v - SLIP_Y * ff - push
		var off := slip_angle - set_to
		tail_room = clampf(-off * signf(x) * -25.0, 0.0, 1.0) * clampf(absf(push) * 30.0, 0.0, 1.0)
		want += clampf(off * 8.5, -0.75, 0.75) * (1.0 - drifting) * clampf((v - 8.0) / 8.0, 0.0, 1.0)
		# Past a healthy angle, stability control steps in.
		esc = lerpf(3.0, 6.0, clampf((absf(slip_angle) - 0.13) / 0.12, 0.0, 1.0))
	var err := want - yaw_r
	# Quick to add steering, slow to take it off: the nose keeps its bite while the tail loads up.
	var lead := 0.40 if err * x > 0.0 or absf(slip_angle) > 0.13 or absf(x) < 0.2 else 0.10
	var alpha := clampf(SLIP_Y * ff + lead * err, -SLIP_Y * 1.15, SLIP_Y * 1.15)
	var nose := xf.origin - xf.basis.z * base_len * 0.5
	var fv := vel + w.cross(nose - xf * center_of_mass)
	var flow := atan2(fv.dot(xf.basis.x), maxf(fv.dot(-xf.basis.z), 1.0))
	var geo := steer_s * STEER_LOCK
	var target := lerpf(geo, flow + alpha, clampf((v - 3.0) / 6.0, 0.0, 1.0))
	if speed < -0.5:
		target = geo
	steer_angle = move_toward(steer_angle, clampf(target, -STEER_LOCK, STEER_LOCK), 16.0 * dt)
	if grounded >= 3 and v > 6.0:
		apply_torque(-xf.basis.y * izz * clampf(err * lerpf(esc, 0.9, drifting), -8.0, 8.0) * (1.0 - 0.75 * daze))


## Engine, turbo and gearbox. Returns torque at the driven wheels.
func _drivetrain(dt: float) -> float:
	hit_cool = maxf(0.0, hit_cool - dt)
	var awd := float(spec["awd"])
	var rear := (omega[2] + omega[3]) * 0.5
	var front := (omega[0] + omega[1]) * 0.5
	var spin_w := lerpf(rear, front, awd * 0.5)
	if in_hand:
		spin_w = maxf(spin_w, speed / wheel_r)
	# Reverse: hold the brake at a standstill.
	if speed < 0.6 and in_brake > 0.4 and in_gas < 0.1 or (gear < 0 and in_brake > 0.4):
		reverse_t += dt
	else:
		reverse_t = 0.0
	if reverse_t > 0.35 and gear >= 0 and speed < 1.0:
		gear = -1
	elif gear < 0 and (in_gas > 0.2 or in_brake < 0.2):
		gear = 0
	var want := in_gas
	if gear < 0:
		want = in_brake * 0.5
	var before := throttle
	throttle = move_toward(throttle, want, dt * 9.0)
	shift_t = maxf(0.0, shift_t - dt)
	var ratio := ratios[maxi(gear, 0)]
	var road_rpm := absf(spin_w) * ratio * 60.0 / TAU
	var idle := 950.0
	var clutch := maxf(idle, redline * 0.42 * throttle) if gear <= 0 else idle
	var target_rpm := maxf(road_rpm, clutch)
	if shift_t > 0.0:
		target_rpm = maxf(road_rpm, idle)
	rpm = lerpf(rpm, target_rpm, 1.0 - exp(-dt * (26.0 if shift_t > 0.0 else 45.0)))
	if gear >= 0 and shift_t <= 0.0:
		var x := road_rpm / redline
		if gear < 5 and x > lerpf(0.52, 0.975, throttle) and drifting < 0.9:
			_shift(gear + 1)
		elif gear > 0 and road_rpm * ratios[gear - 1] / ratio < redline * lerpf(0.42, 0.78, throttle):
			_shift(gear - 1)
	var x := clampf(rpm / redline, 0.0, 1.05)
	var spool := throttle * smoothstep(0.20, 0.48, x)
	if shift_t > 0.0:
		spool *= 0.75
	if spool < boost - 0.35 and boost > 0.45 and before - throttle > 0.02:
		blow_off.emit(boost)
		boost *= 0.45
	boost = move_toward(boost, spool, dt / (float(spec["spool"]) if spool > boost else 0.16))
	psi = boost * float(spec["psi"]) - (1.0 - throttle) * 6.0 * (1.0 - boost)
	var torque := float(spec["torque"]) * torque_shape(x, float(spec["peak"])) * (1.0 + float(spec["boost"]) * boost) * throttle
	if rpm > redline * 1.01 or shift_t > 0.0:
		torque = 0.0
	# Engine braking off the throttle.
	torque -= float(spec["torque"]) * 0.13 * x * (1.0 - throttle)
	if absf(speed) < 1.0 and throttle < 0.05:
		torque = 0.0
	if in_hand:
		torque *= 0.35
	return torque * ratio * 0.90 * (-0.6 if gear < 0 else 1.0)


func _shift(to: int) -> void:
	var up := to > gear
	gear = to
	shift_t = 0.13 if up else 0.09
	if up and throttle > 0.6:
		if boost > 0.4:
			blow_off.emit(boost * 0.8)
		if rpm > redline * 0.78:
			visual.pop_flame(0.55 + 0.45 * boost)
	elif not up and rpm > redline * 0.6 and speed > 25.0:
		visual.pop_flame(0.45)
	shifted.emit(up, rpm / redline)


## Any change of velocity the car's own forces do not explain is a collision.
func _detect_hit(vel: Vector3, dt: float) -> void:
	if not have_last or hit_cool > 0.0:
		return
	var expect := last_vel + (last_force / mass + Vector3.DOWN * G) * dt
	var dv := vel - expect
	if dv.length() < 0.25:
		return
	var other: Node = null
	for b in get_colliding_bodies():
		if b is TrafficCar:
			other = b
			break
		if b is StaticBody3D and (b as StaticBody3D).collision_layer == Road.LAYER_WALL:
			other = b
	if other == null:
		return
	hit.emit(dv.length(), other, dv.normalized())


func _dress(dt: float) -> void:
	for i in 4:
		visual.set_wheel(i, clampf(comp[i], -DROOP, 0.11), steer_angle)
	visual.roll((omega[0] + omega[1]) * 0.5 * dt)
	var b := in_brake > 0.05 and gear >= 0
	if b != braking:
		braking = b
		visual.set_brake(1.0 if b else 0.0)


func _process(delta: float) -> void:
	if visual == null or road == null:
		return
	visual.fade_flame(delta)
	# The shadow, beams and underglow lie on the road under the car.
	var t := get_global_transform_interpolated()
	road.project(t.origin, road_s)
	var h := t.origin.y - road.pr_y
	var f := road.frame(road.pr_s, road.pr_u)
	var ahead := -t.basis.z
	ahead = (ahead - f.basis.y * ahead.dot(f.basis.y)).normalized()
	visual.ground.global_transform = Transform3D(Basis(ahead.cross(f.basis.y), f.basis.y, -ahead), f.origin)
	var on := clampf(1.0 - (absf(h) - 0.15) * 1.2, 0.0, 1.0) * clampf(t.basis.y.y * 2.0 - 0.8, 0.0, 1.0)
	visual.ground_mat.set_shader_parameter("ground", on)
