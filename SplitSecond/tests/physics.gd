extends Node
## Drives every car through a straight-line, braking, cornering, lane-change and drift test on
## a straight flat road and checks the numbers are those of a real, stable car.
##   godot --headless --fixed-fps 60 --path . res://tests/physics.tscn [-- car=<id>] [trace=1]

var road: Road
var car: PlayerCar
var bad := 0
var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_all()


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("    FAIL  ", what)


func tick(n := 1) -> void:
	for _i in n:
		await get_tree().physics_frame
		road.advance(car.road_s)
		var p := car.global_position
		if Vector2(p.x, p.z).length() > Road.SHIFT_AT:
			road.shift(p)
			car.global_position -= p


func fresh(id: String, levels: Dictionary, v: float, u := 0.0) -> void:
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
	add_child(car)
	car.visual.setup(id, Color.WHITE, Color.BLACK, false)
	car.place(20.0, u, v)
	await tick(2)


func _all() -> void:
	var stock := Save.fresh("hoshida-raiko")["levels"] as Dictionary
	var full := stock.duplicate()
	for k: String in full:
		full[k] = 5
	var ids: Array = Catalog.ORDER if not args.has("car") else [args["car"]]
	for id: String in ids:
		for lv: Dictionary in [stock, full]:
			await _bench(id, lv, "stock" if lv == stock else "maxed")
	print("physics: %d failed" % bad)
	get_tree().quit(1 if bad else 0)


func _bench(id: String, levels: Dictionary, label: String) -> void:
	var line := "%-24s %s" % [id, label]
	# At rest: settles level, does not creep.
	await fresh(id, levels, 0.0)
	await tick(240)
	var rest := car.global_position
	var ride := car.global_position.y
	await tick(240)
	check(rest.distance_to(car.global_position) < 0.05, "creeps at rest %.3f m" % rest.distance_to(car.global_position))
	check(absf(ride) < 0.03, "rides at the wrong height %.3f" % ride)
	# Launch.
	car.in_gas = 1.0
	var t := 0.0
	var t100 := 0.0
	var t200 := 0.0
	var worst := 0.0
	var t_max := 75.0
	var before := 0.0
	var squat := 0.0
	while t < t_max:
		await tick()
		t += 1.0 / 120.0
		if t100 == 0.0 and car.speed > 27.78:
			t100 = t
		if t200 == 0.0 and car.speed > 55.56:
			t200 = t
		worst = maxf(worst, absf(car.road_u))
		squat = maxf(squat, rad_to_deg(asin(-car.global_basis.z.y)))
		if fposmod(t, 6.0) < 0.008:
			if t > 20.0 and car.speed - before < 0.12:
				break
			before = car.speed
	var top := car.speed
	line += "  0-100 %.2fs  0-200 %.1fs  top %d km/h (gear %d)" % [t100, t200, int(top * 3.6), car.gear + 1]
	check(t100 > 1.8 and t100 < 7.5, "0-100 %.2f" % t100)
	check(worst < 0.3, "wanders %.2f m in a straight line" % worst)
	var rated := float(Catalog.ratings(id, levels)["top"])
	check(absf(top - rated) / rated < 0.06, "garage says %d km/h, does %d" % [int(rated * 3.6), int(top * 3.6)])
	# Brake from 200.
	await fresh(id, levels, 55.56)
	car.in_brake = 1.0
	var s0 := car.odometer
	t = 0.0
	var peak_g := 0.0
	var dive := 0.0
	while car.speed > 0.4 and t < 12.0:
		await tick()
		t += 1.0 / 120.0
		peak_g = minf(peak_g, car.long_g)
		dive = maxf(dive, rad_to_deg(asin(car.global_basis.z.y)))
	line += "  200-0 %dm %.2fg" % [int(car.odometer - s0), -peak_g]
	check(car.odometer - s0 < 185.0 and car.odometer - s0 > 70.0, "200-0 in %d m" % int(car.odometer - s0))
	check(absf(car.road_u) < 0.4, "pulls %.2f m under braking" % car.road_u)
	# Lane change at 180 km/h: full stick until most of the way over, then let go.
	for v: float in [50.0, 75.0]:
		await fresh(id, levels, v, -2.0)
		car.in_gas = 0.5
		await tick(30)
		var u0 := car.road_u
		car.in_steer = 1.0
		t = 0.0
		var roll := 0.0
		var g := 0.0
		var settle := 0.0
		var over := 0.0
		var t_lane := 0.0
		while t < 4.0:
			await tick()
			t += 1.0 / 120.0
			if car.road_u - u0 > 2.1:
				car.in_steer = 0.0
			if t_lane == 0.0 and car.road_u - u0 > 3.6:
				t_lane = t
			roll = maxf(roll, absf(rad_to_deg(asin(car.global_basis.x.y))))
			g = maxf(g, absf(car.lat_g))
			over = maxf(over, car.road_u - u0)
			var lat := car.linear_velocity.dot(Vector3.RIGHT)
			if absf(lat) > 0.35:
				settle = t
			if args.has("trace") and int(t * 120.0) % 12 == 0:
				print("      t %.2f u %+.2f lat %+.2f yaw %+.3f slip %+.3f steer %+.3f g %+.2f" % [t, car.road_u - u0, lat, -car.angular_velocity.y, car.slip_angle, car.steer_angle, car.lat_g])
		line += "  | %d: lane %.2fs over %.1f settle %.2fs %.2fg roll %.1f" % [int(v * 3.6), t_lane, over, settle, g, roll]
		check(t_lane > 0.0 and t_lane < 1.5, "lane change takes %.2f s" % t_lane)
		check(settle < 2.2, "still weaving after %.2f s" % settle)
		check(over < 6.2, "a lane change carries it %.1f m" % over)
		check(car.global_basis.y.y > 0.99, "left leaning")
	# Handbrake: rotates, holds, and gathers itself up.
	await fresh(id, levels, 30.0, -6.0)
	car.in_gas = 0.8
	car.in_steer = 1.0
	car.in_hand = true
	var slip := 0.0
	for _i in 78:
		await tick()
		slip = maxf(slip, absf(car.slip_angle))
	car.in_hand = false
	car.in_steer = -0.3
	for _i in 60:
		await tick()
		slip = maxf(slip, absf(car.slip_angle))
	car.in_steer = 0.0
	await tick(260)
	line += "  | drift %d deg, after %d km/h slip %.1f" % [int(rad_to_deg(slip)), int(car.speed * 3.6), rad_to_deg(car.slip_angle)]
	check(slip > 0.25, "the handbrake barely turns it: %.0f deg" % rad_to_deg(slip))
	check(slip < 1.3, "the handbrake spins it: %.0f deg" % rad_to_deg(slip))
	check(absf(car.slip_angle) < 0.12, "never recovers from the drift")
	# Slaloming flat out must never spin or roll it.
	await fresh(id, levels, 60.0)
	car.in_gas = 1.0
	car.in_steer = 1.0
	var tip := 1.0
	slip = 0.0
	var wide := 0.0
	for i in 1200:
		# Full lock each way, swapping as soon as the car is going to end up a lane over.
		var ends := car.road_u + car.linear_velocity.x * 0.5
		if absf(ends) > 2.0:
			car.in_steer = -signf(ends)
		await tick()
		wide = maxf(wide, absf(car.road_u))
		tip = minf(tip, car.global_basis.y.y)
		slip = maxf(slip, absf(car.slip_angle))
	line += "  | slalom slip %.0f tilt %.0f" % [rad_to_deg(slip), rad_to_deg(acos(tip))]
	check(slip < 0.30, "spins in the slalom: %.0f deg" % rad_to_deg(slip))
	check(tip > 0.98, "rolls over in the slalom")
	line += " wide %.1f" % wide
	# Into the barrier at growing angles: it scrapes along, upright, facing the right way.
	for angle: float in [4.0, 9.0, 15.0]:
		await fresh(id, levels, 60.0, 7.5)
		var a := deg_to_rad(angle)
		car.global_basis = Basis(Vector3.UP, -a) * car.global_basis
		car.linear_velocity = -car.global_basis.z * 60.0
		car.in_gas = 1.0
		car.in_steer = 0.4
		var hits := [0, 0.0]
		car.hit.connect(func(dv: float, _o: Node, _d: Vector3) -> void:
			hits[0] += 1
			hits[1] = maxf(hits[1], dv))
		tip = 1.0
		slip = 0.0
		var high := 0.0
		for i in 360:
			await tick()
			if i == 60:
				car.in_steer = 0.0
			tip = minf(tip, car.global_basis.y.y)
			slip = maxf(slip, absf(car.slip_angle))
			high = maxf(high, car.global_position.y)
		line += "  | wall %d: dv %.1f left %d km/h tilt %.0f slip %.0f high %.2f" % [int(angle), hits[1], int(car.speed * 3.6), rad_to_deg(acos(clampf(tip, -1.0, 1.0))), rad_to_deg(slip), high]
		check(hits[0] > 0, "never notices the wall")
		check(tip > 0.93, "climbs the wall")
		check(car.road_u < Road.WALL_R, "goes through the wall")
		if angle < 14.0:
			check(car.speed > 35.0, "a scrape stops it")
			check(slip < 0.6, "a scrape spins it: %.0f deg" % rad_to_deg(slip))
	# Leaning on each barrier for half a kilometre, over every joint: a smooth grind, no snags.
	for side: float in [-1.0, 1.0]:
		await fresh(id, levels, 50.0, side * 6.0)
		car.in_gas = 1.0
		car.in_steer = side
		slip = 0.0
		var snag := [0.0]
		var from := car.odometer
		car.hit.connect(func(dv: float, _o: Node, _d: Vector3) -> void: snag[0] = maxf(snag[0], dv))
		for i in 1200:
			await tick()
			slip = maxf(slip, absf(car.slip_angle))
		line += "  | grind %dm worst %.1f at %d km/h" % [int(car.odometer - from), snag[0], int(car.speed * 3.6)]
		check(snag[0] < 9.0, "snags on the barrier: %.1f" % snag[0])
		check(slip < 0.35, "the barrier spins it: %.0f deg" % rad_to_deg(slip))
		check(car.speed > 25.0, "the barrier stops it")
	print(line, "  squat %.1f dive %.1f" % [squat, dive])
