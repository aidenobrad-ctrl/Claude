extends Node
## Stages single passes with exact spacing and checks how each one is scored.
##   godot --headless --fixed-fps 60 --path . res://tests/scoring.tscn

var bad := 0
var loose := false                # the first car staged was knocked out of its driver's hands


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
func stage(cars: Array, air: float, side: float, bending := false, v := 55.0, combo := 1.0) -> Run:
	var r := Run.new()
	r.sim_seed = 6
	r.sim_route = [0, 4, 1]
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
		r.traffic.cars.append(c)
		made.append(c)
	d.u = Road.lane_u(int(cars[0][1])) + side * (made[0].half_w + float(r.car.meta["width"]) * 0.5 + air)
	r.car.place(r.car.road_s, d.u, v)
	r.set_physics_process(true)
	r.score = 0.0
	r.combo = combo
	r.combo_t = 9.0
	if bending:
		r.focus = 1.0
		r.bending = true
	loose = false
	for _i in 900:
		await get_tree().process_frame
		loose = loose or made[0].state == TrafficCar.LOOSE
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
	var wide := r.score
	check(r.passes == 1 and r.close_count == 0 and r.focus == 0.0 and wide > 0.0, "2.2 m of air is just a pass, worth %d" % int(wide))
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0)
	var near := r.score
	check(r.close_count == 1 and r.focus > 0.05 and near > wide * 1.5, "1.0 m pays more, %d, and charges SPLIT" % int(near))
	var fast := r.speed_mult()
	await done(r)
	r = await stage([[60, 1]], 0.35, 1.0)
	check(r.razor_count == 1 and r.score > near * 1.3 and r.combo > 1.3, "0.35 m pays the most, %d, and builds the combo to x%.1f" % [int(r.score), r.combo])
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0, true)
	check(r.close_count == 1 and r.score > near * 1.5, "worth double in bullet time: %d against %d" % [int(r.score), int(near)])
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0, false, 80.0)
	check(r.speed_mult() > fast * 1.25 and r.score > near * 1.2, "the same pass at x%.1f speed pays more: %d" % [r.speed_mult(), int(r.score)])
	await done(r)
	r = await stage([[60, 1], [66, 3]], 0.9, 1.0)
	check(r.split_count == 1 and r.passes == 2, "between two cars counts as both, and a bonus: %d" % int(r.score))
	await done(r)
	r = await stage([[60, 1], [110, 3]], 0.9, 1.0)
	check(r.split_count == 0 and r.passes == 2, "two cars far apart are two passes")
	await done(r)
	r = await stage([[60, 1]], 1.0, 1.0, false, 32.0)
	check(r.passes == 0 and r.score == 0.0, "creeping past does not count")
	await done(r)
	for over: float in [0.25, 0.40]:
		r = await stage([[60, 1]], -over, 1.0, false, 55.0, 3.0)
		check(r.passes == 0 and r.combo == 1.0 and r.traffic.cars[0].touched and r.kmh() > 120.0, "clipping a corner by %d cm: no points, combo gone, still driving at %d km/h" % [int(over * 100.0), int(r.kmh())])
		await done(r)
	r = await stage([[60, 1]], -1.2, 1.0, false, 55.0, 3.0)
	check(not r.over and r.combo == 1.0 and r.score == 0.0 and loose, "driving into the back of one ends the combo, not the run")
	await done(r)
	# With nobody to pass the combo holds a while, then drains away.
	r = await stage([[60, 1]], 0.35, 1.0)
	var held := r.combo
	for _i in int(r.combo_len * 60.0) - 90:
		await get_tree().process_frame
	check(r.combo == held, "a combo holds")
	for _i in 200:
		await get_tree().process_frame
	check(r.combo == 1.0, "and then drains back to x1")
	await done(r)
	print("scoring: %d failed" % bad)
	get_tree().quit(1 if bad else 0)
