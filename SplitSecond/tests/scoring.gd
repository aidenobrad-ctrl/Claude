extends Node
## Stages single passes with exact spacing and checks how each one is scored.
##   godot --headless --fixed-fps 60 --path . res://tests/scoring.tscn

var bad := 0


class Driver:
	extends Node
	var u := 0.0
	var v := 55.0
	func drive(run: Run, _dt: float) -> void:
		var car := run.car
		var lat := car.linear_velocity.dot(Vector3(cos(car.road_heading), 0, sin(car.road_heading)))
		car.in_steer = clampf((u - car.road_u) * 1.6 - lat * 0.5, -1.0, 1.0)
		car.in_gas = 1.0 if car.speed < v else 0.0
		car.in_brake = 0.0


func check(ok: bool, what: String) -> void:
	print("  ", "ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1


## Passes cars given as [metres ahead, lane], leaving `air` metres beside the first of them.
func stage(cars: Array, air: float, side: float, bending := false, v := 55.0) -> Run:
	var r := Run.new()
	r.sim_seed = 6
	var d := Driver.new()
	d.v = v
	r.bot = d
	r.add_child(d)
	add_child(r)
	r.set_physics_process(false)
	for c in r.traffic.cars:
		c.retire()
	r.traffic.cars.clear()
	r.traffic.player.odometer = 0.0
	r.traffic.next_gap = 100000.0
	var made: Array[TrafficCar] = []
	for spec: Array in cars:
		var c: TrafficCar = r.traffic.pool.filter(func(x: TrafficCar) -> bool: return not x.active and x.kind == "halden-linea")[0]
		c.launch(r.road, r.car.road_s + float(spec[0]), int(spec[1]), 27.0, r.traffic.rng)
		c.lane_off = 0.0
		c.timer = 1000.0
		r.traffic.cars.append(c)
		made.append(c)
	d.u = Road.lane_u(int(cars[0][1])) + side * (made[0].half_w + float(r.car.meta["width"]) * 0.5 + air)
	r.car.place(r.car.road_s, d.u, v)
	r.set_physics_process(true)
	r.score = 0.0
	if bending:
		r.focus = 1.0
		r.bending = true
	for _i in 900:
		await get_tree().process_frame
		if bending:
			r.focus = 1.0
		if made.all(func(c: TrafficCar) -> bool: return c.s < r.car.road_s - 12.0):
			break
	return r


func done(r: Run) -> void:
	r.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Engine.time_scale = 1.0


func _ready() -> void:
	Save.path = "user://scoring.json"
	var r := await stage([[60, 1]], 2.2, 1.0)
	check(r.near_count + r.razor_count + r.split_count == 0 and r.combo == 0, "2.2 m of air is just a pass")
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0)
	check(r.near_count == 1 and r.razor_count == 0 and r.combo == 1 and r.focus > 0.05, "1.0 m is a near miss")
	var plain := r.score
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0, true)
	check(r.near_count == 1 and r.score > plain * 1.5, "worth double in bullet time: %d against %d" % [int(r.score), int(plain)])
	await done(r)
	r = await stage([[60, 1]], 0.35, 1.0)
	check(r.razor_count == 1 and r.combo == 2, "0.35 m is a razor cut")
	await done(r)
	r = await stage([[60, 1], [66, 3]], 0.9, 1.0)
	check(r.split_count == 1 and r.combo >= 3, "between two cars is threading the gap (combo %d)" % r.combo)
	await done(r)
	r = await stage([[60, 1], [110, 3]], 0.9, 1.0)
	check(r.split_count == 0 and r.near_count == 1, "two cars far apart are two passes")
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0, false, 32.0)
	check(r.near_count == 0, "creeping past does not count")
	await done(r)
	for over: float in [0.05, 0.25]:
		r = await stage([[60, 1]], -over, 1.0)
		check(r.near_count + r.razor_count == 0 and r.combo == 0 and not r.car.wrecked and r.traffic.cars[0].touched, "clipping a corner by %d cm is a scrape: no points, still driving at %d km/h" % [int(over * 100.0), int(r.kmh())])
		await done(r)
	r = await stage([[60, 1]], -1.2, 1.0)
	var loose := r.traffic.cars[0].state == TrafficCar.LOOSE
	check(r.car.wrecked and loose, "driving into the back of one is")
	await done(r)
	print("scoring: %d failed" % bad)
	get_tree().quit(1 if bad else 0)
