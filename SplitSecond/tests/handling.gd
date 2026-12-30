extends Node
## Measures how the car turns on an open pad: how fast it bites, how hard it corners, how it
## changes direction and what the tail does. Prints the numbers and checks they stay lively
## and controllable.
##   godot --headless --fixed-fps 60 --path . res://tests/handling.tscn [-- car=<id>] [trace=1]

const DT := 1.0 / 120.0

var road: Road
var car: PlayerCar
var pad: StaticBody3D
var bad := 0
var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	pad = StaticBody3D.new()
	pad.collision_layer = Road.LAYER_ROAD
	pad.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 2, 3000)
	cs.shape = box
	cs.position.y = -1.0
	pad.add_child(cs)
	add_child(pad)
	_all()


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("    FAIL  ", what)


func fresh(id: String, levels: Dictionary, kmh: float) -> void:
	if road:
		road.queue_free()
		car.queue_free()
		await get_tree().physics_frame
	road = Road.new()
	road.hold_k = 1000000
	road.hold_g = 1000000
	add_child(road)
	road.build(1)
	car = PlayerCar.new()
	car.setup(id, levels, road)
	car.sensitivity = float(args.get("steer", "1"))
	add_child(car)
	car.visual.setup(id, Color.WHITE, Color.BLACK, false)
	car.collision_mask = Road.LAYER_ROAD
	car.cushion = false           # there are no barriers on the pad
	car.place(20.0, 0.0, kmh / 3.6)
	car.in_gas = 0.35
	for _i in 30:
		await get_tree().physics_frame


func roll() -> float:
	return absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0))))


func _all() -> void:
	var ids: Array = Catalog.ORDER if not args.has("car") else [args["car"]]
	for id: String in ids:
		await _bench(id, Save.fresh(id)["levels"])
	print("handling: %d failed" % bad)
	get_tree().quit(1 if bad else 0)


func _bench(id: String, levels: Dictionary) -> void:
	print(id)
	for kmh: float in [100.0, 180.0, 270.0]:
		# Full lock from straight, held for a second.
		await fresh(id, levels, kmh)
		var f0 := -car.global_basis.z
		var r0 := car.global_basis.x
		var from := car.global_position
		car.in_steer = 1.0
		var g := PackedFloat64Array()
		var yaw := PackedFloat64Array()
		var side_half := 0.0
		var lean := 0.0
		var t_lane := 0.0
		for i in 120:
			await get_tree().physics_frame
			g.append(car.lat_g)
			yaw.append(-car.angular_velocity.y)
			lean = maxf(lean, roll())
			var x := (car.global_position - from).dot(r0)
			if i == 59:
				side_half = x
			if t_lane == 0.0 and x > 3.4:
				t_lane = (i + 1) * DT
			if args.has("trace") and i % 6 == 0:
				print("      t %.2f x %.2f g %.2f yaw %.3f slip %+.3f steer %+.3f roll %.1f  loads %s" % [i * DT, x, car.lat_g, yaw[i], car.slip_angle, car.steer_angle, roll(), Array(car.load_n).map(func(n: float) -> int: return int(n))])
		var side := (car.global_position - from).dot(r0)
		var peak := 0.0
		for x in g:
			peak = maxf(peak, x)
		var t90 := 0.0
		while t90 < 119 and g[int(t90)] < peak * 0.9:
			t90 += 1
		var hold := 0.0
		for i in range(90, 120):
			hold += g[i] / 30.0
		var top_yaw := 0.0
		for x in yaw:
			top_yaw = maxf(top_yaw, x)
		var turned := rad_to_deg(acos(clampf(f0.dot(-car.global_basis.z), -1.0, 1.0)))
		# Then straight over to full lock the other way.
		car.in_steer = -1.0
		var t_flip := 0.0
		var worst := 0.0
		for i in 120:
			await get_tree().physics_frame
			worst = maxf(worst, absf(car.slip_angle))
			lean = maxf(lean, roll())
			if t_flip == 0.0 and car.lat_g < -peak * 0.9:
				t_flip = (i + 1) * DT
		car.in_steer = 0.0
		var t_calm := 0.0
		for i in 240:
			await get_tree().physics_frame
			if absf(car.angular_velocity.y) > 0.04:
				t_calm = (i + 1) * DT
		print("  %3d km/h  bite %.2fs  peak %.2fg  holds %.2fg  a lane in %.2fs  moved %.1fm at 0.5s, %.1fm at 1s  turned %.0f deg  yaw peak/steady %.2f  flip %.2fs  worst slip %.0f deg  lean %.1f  calm %.2fs" % [int(kmh), (t90 + 1) * DT, peak, hold, t_lane, side_half, side, turned, top_yaw / maxf(yaw[119], 0.001), t_flip, rad_to_deg(worst), lean, t_calm])
		check(worst < 0.5, "a hard flick spins it: %.0f deg" % rad_to_deg(worst))
		check(t_flip > 0.0, "never gets to full cornering the other way")
	# Taps, on the road with lane assist: short ones must stay small and settle at once, or
	# threading a gap would be a lottery.
	var taps := ""
	for ms: int in [60, 120, 200, 300]:
		await fresh(id, levels, 180.0)
		var u0 := car.road_u
		car.in_steer = 1.0
		for _i in int(ms * 0.12):
			await get_tree().physics_frame
		car.in_steer = 0.0
		var rest := 0.0
		var far := 0.0
		for i in 180:
			await get_tree().physics_frame
			far = maxf(far, car.road_u - u0)
			if absf(car.linear_velocity.x) > 0.25:
				rest = (i + 1) * DT
		taps += "  %d ms %.1fm in %.2fs" % [ms, car.road_u - u0, ms * 0.001 + rest]
		check(far - (car.road_u - u0) < 0.35, "a %d ms tap swings back %.2f m" % [ms, far - (car.road_u - u0)])
		check(rest < 0.9, "still sliding %.2f s after a tap" % rest)
		if ms == 60:
			check(far < 0.9, "the shortest tap jumps %.1f m" % far)
	print("  taps at 180 km/h:", taps)
	# Round and round at 80 km/h: the tightest circle it can hold.
	await fresh(id, levels, 80.0)
	car.in_steer = 1.0
	var sum_g := 0.0
	var sum_r := 0.0
	var n := 0
	for i in 480:
		car.in_gas = 0.75 if car.speed < 80.0 / 3.6 else 0.0
		await get_tree().physics_frame
		if i > 240:
			sum_g += car.lat_g
			sum_r += car.speed / maxf(-car.angular_velocity.y, 0.01)
			n += 1
	print("  circle at 80 km/h: %.2f g, %.0f m radius" % [sum_g / n, sum_r / n])
	# Flat out at full lock out of a slow corner: rear-drive cars step out, and stay catchable.
	await fresh(id, levels, 85.0)
	car.assist = false            # or it would steer back towards the road once released
	car.in_steer = 1.0
	car.in_gas = 1.0
	var out := 0.0
	for _i in 180:
		await get_tree().physics_frame
		out = maxf(out, absf(car.slip_angle))
	car.in_steer = 0.0
	var back := 0.0
	for i in 240:
		await get_tree().physics_frame
		if absf(car.slip_angle) > 0.05:
			back = (i + 1) * DT
	print("  power slide from 85 km/h: %.0f deg, straight again in %.2fs, %d km/h" % [rad_to_deg(out), back, int(car.speed * 3.6)])
	check(out < 0.45, "full power at full lock spins it: %.0f deg" % rad_to_deg(out))
	check(back < 1.5, "the slide will not come back")
	# Lifting off mid-corner should tuck the nose in, and flooring it should not spin the car.
	await fresh(id, levels, 140.0)
	car.in_steer = 0.8
	car.in_gas = 0.4
	for _i in 100:
		await get_tree().physics_frame
	var y0 := -car.angular_velocity.y
	var a0 := car.slip_angle
	car.in_gas = 0.0
	for _i in 40:
		await get_tree().physics_frame
	var y1 := -car.angular_velocity.y
	car.in_gas = 1.0
	var tail := 0.0
	for _i in 200:
		await get_tree().physics_frame
		tail = maxf(tail, absf(car.slip_angle))
	print("  at 140 km/h: yaw %.3f, lifting off %.3f, floored the tail goes %.0f deg (from %.0f)" % [y0, y1, rad_to_deg(tail), rad_to_deg(absf(a0))])
	check(tail < 0.6, "flooring it in a corner spins it: %.0f deg" % rad_to_deg(tail))
