extends Node
## Crashes the car in every way there is and checks what follows: it is never the end. Either
## the driver catches it, or after five seconds the car is put back as a ghost, traffic passes
## through it, and it turns solid again once it is clear.
##   godot --headless --fixed-fps 60 --path . res://tests/recover.tscn [-- verbose=1]

var bad := 0
var args := {}


## Just holds the brake.
class Reverse:
	extends Node

	func drive(run: Run, _dt: float) -> void:
		run.car.in_steer = 0.0
		run.car.in_gas = 0.0
		run.car.in_brake = 1.0
		run.car.in_hand = false


## Keeps to a line and corrects a slide the way a player would: steer to where the road goes.
class Hands:
	extends Node
	var u := 0.0
	var on := true

	func drive(run: Run, _dt: float) -> void:
		var car := run.car
		car.in_gas = 1.0
		car.in_brake = 0.0
		car.in_hand = false
		car.in_steer = 0.0
		if on:
			var f := Road.forward(car.road_heading)
			var nose := -car.global_basis.z
			var off := atan2(nose.x * f.z - nose.z * f.x, nose.dot(f))   # positive: pointing left
			var lat := car.linear_velocity.dot(Vector3(-f.z, 0, f.x))
			car.in_steer = clampf(off * 2.6 + (u - car.road_u) * 0.10 - lat * 0.10, -1.0, 1.0)


func check(ok: bool, what: String) -> void:
	print("  ", "ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Save.path = "user://recover.json"
	Save.car = "halden-aster-gt"
	Save.owned[Save.car] = Save.fresh(Save.car)
	_go()


## A run with a single other car, `ahead` metres on, and the player `off` metres to its side.
func stage(ahead: float, off: float, v: float, hands: bool, kind := "halden-linea") -> Run:
	var r := Run.new()
	r.sim_seed = 6
	r.sim_route = [0, 4, 1]
	var h := Hands.new()
	h.on = hands
	r.bot = h
	r.add_child(h)
	add_child(r)
	for c in r.traffic.cars:
		c.retire()
	r.traffic.cars.clear()
	r.traffic.next_gap = 1e9
	var c: TrafficCar = r.traffic.pool.filter(func(x: TrafficCar) -> bool: return x.kind == kind)[0]
	c.launch(r.road, r.car.road_s + ahead, 2, 27.0, r.traffic.rng)
	c.lane_off = 0.0
	r.traffic.cars.append(c)
	h.u = Road.lane_u(2) + off
	r.car.place(r.car.road_s, h.u, v)
	r.score = 5000.0
	r.combo = 3.0
	r.combo_t = 3.0
	return r


func done(r: Run) -> void:
	r.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _go() -> void:
	var caught := {true: 0, false: 0}
	var n := {true: 0, false: 0}
	var spun := 0
	for hands: bool in [true, false]:
		for kind: String in ["halden-linea", "ironbark-hauler"]:
			for v: float in [45.0, 60.0, 80.0]:
				for off: float in [0.0, 0.8, 1.4, -1.6]:
					var r := await stage(30.0, off, v, hands, kind)
					var worst := 0.0
					var slow := 999.0
					var longest := 0.0
					var top := 0.0
					for i in 960:
						await get_tree().physics_frame
						if r.restarts > 0:
							break
						var facing := (-r.car.global_basis.z).dot(Road.forward(r.car.road_heading))
						worst = maxf(worst, rad_to_deg(acos(clampf(facing, -1.0, 1.0))))
						slow = minf(slow, r.car.speed)
						longest = maxf(longest, r.lost_t)
						top = maxf(top, r.hit_sum)
					n[hands] += 1
					if r.restarts == 0:
						caught[hands] += 1
					if worst > 30.0:
						spun += 1
					if args.has("verbose"):
						print("    %-16s %3d km/h  %+.1f m  %s  hit %4.1f  turned %3.0f deg  slowest %3d km/h  out of control %.1f s  %s" % [kind, int(v * 3.6), off, "driven" if hands else "hands off", top, worst, int(slow * 3.6), longest, "RESTART" if r.restarts else "caught"])
					if r.over:
						check(false, "a crash ended the run")
					if r.restarts == 0 and r.score < 5000.0:
						check(false, "a caught crash cost the score")
					if r.hit_sum > 0.0 and r.combo > 2.9:
						check(false, "a crash left the combo alone")
					await done(r)
	print("  caught %d of %d with hands on the wheel, %d of %d without; %d turned the car more than 30 degrees" % [caught[true], n[true], caught[false], n[false], spun])
	check(caught[true] >= n[true] * 0.6, "a driver who corrects mostly saves it")
	check(spun >= 6, "crashes are violent enough to need saving")

	# Facing the wrong way and doing nothing about it.
	var r := await stage(400.0, 0.0, 30.0, false)
	r.car.global_basis = Basis(Vector3.UP, PI) * r.car.global_basis
	r.car.linear_velocity *= 0.2
	var credits := Save.credits
	var t := 0.0
	while r.restarts == 0 and t < 9.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		if t > 1.0:
			r.car.in_gas = 0.0
	check(absf(t - Run.RECOVER_T) < 0.6, "left alone it goes back on the road after %.1f s" % t)
	check(r.car.ghost and r.score == 0.0 and Save.credits - credits == Save.credits_for(5000), "as a ghost, score at zero, and the old score is banked: +%d" % (Save.credits - credits))
	var facing := (-r.car.global_basis.z).dot(Road.forward(r.car.road_heading))
	check(facing > 0.99 and r.car.speed > 25.0, "pointing down the road at %d km/h" % int(r.kmh()))
	# Drive it straight through a car that is right in front.
	var c := r.traffic.cars[0]
	c.launch(r.road, r.car.road_s + 25.0, Road.lane_of(r.car.road_u), 20.0, r.traffic.rng)
	var through := false
	t = 0.0
	while r.car.ghost and t < 20.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		if absf(c.s - r.car.road_s) < 1.0:
			through = true
	check(through and not c.touched and c.state == TrafficCar.CRUISE and r.score == 0.0, "traffic passes straight through, and pays nothing")
	check(absf(t - Run.GHOST_T) < 0.3, "solid again after %.1f s" % t)
	# Still inside another car when the time is up: it waits.
	r.car.set_ghost(true)
	r.ghost_t = 0.2
	c.launch(r.road, r.car.road_s, Road.lane_of(r.car.road_u), r.car.speed, r.traffic.rng)
	c.u = r.car.road_u
	for _i in 60:
		c.v = r.car.speed
		await get_tree().physics_frame
	check(r.car.ghost, "it never turns solid inside another car")
	c.gone = true
	c.s -= 60.0
	for _i in 30:
		await get_tree().physics_frame
	check(not r.car.ghost and r.car.collision_layer == 4, "and does once clear")
	await done(r)

	# Holding the brake backs the car up, but never past the road that is still there.
	r = await stage(400.0, 0.0, 10.0, false)
	var back := Reverse.new()
	r.bot = back
	r.add_child(back)
	r.car.set_ghost(true)    # so that the traffic coming up from behind is not in the way
	r.ghost_t = 1e9
	var slowest := 0.0
	for _i in 120 * 40:
		await get_tree().physics_frame
		slowest = minf(slowest, r.car.speed)
		if r.restarts > 0:
			break
	check(slowest < -5.0, "holding the brake reverses, at %d km/h" % int(-slowest * 3.6))
	check(r.restarts == 1 and absf(r.car.global_position.y - r.road.point(r.car.road_s, 0.0).y) < 2.0, "backing up to the end of the road puts it back too")
	await done(r)

	# Somehow under the road.
	r = await stage(400.0, 0.0, 30.0, true)
	r.car.global_position.y -= 9.0
	for _i in 10:
		await get_tree().physics_frame
	check(r.restarts == 1 and r.car.ghost and r.car.global_position.y > r.road.point(r.car.road_s, 0.0).y - 1.0, "a car that falls through is put back")
	await done(r)

	# The results are left open on a hill.
	r = Run.new()
	r.sim_seed = 4
	r.sim_route = [2, 3, 1]
	add_child(r)
	await get_tree().physics_frame
	r.car.place(500.0, 0.0, 20.0)
	r.finish()
	for _i in 120 * 25:
		await get_tree().physics_frame
	var stopped := r.car.road_s
	for _i in 120 * 60:
		await get_tree().physics_frame
	check(absf(r.car.road_s - stopped) < 4.0 and absf(r.car.global_position.y - r.road.point(r.car.road_s, 0.0).y) < 2.0, "after the run it stays parked: moved %.1f m in a minute" % absf(r.car.road_s - stopped))
	await done(r)
	print("recover: %d failed" % bad)
	get_tree().quit(1 if bad else 0)
