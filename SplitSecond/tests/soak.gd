extends Node
## Plays whole runs with the test driver and watches the traffic's manners the entire time.
##   godot --headless --fixed-fps 60 --path . res://tests/soak.tscn -- [minutes=10] [car=] [seed=] [verbose=1]

const Bot := preload("res://tests/bot.gd")
var bad := 0
var args := {}
var fails := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Save.path = "user://soak.json"
	Save.car = args.get("car", "hoshida-raiko")
	Save.owned[Save.car] = Save.fresh(Save.car)
	_go()


func fail(what: String, detail := "") -> void:
	bad += 1
	fails[what] = int(fails.get(what, 0)) + 1
	if fails[what] <= 3:
		print("    FAIL  ", what, "  ", detail)


func _go() -> void:
	var left := float(args.get("minutes", "10")) * 60.0
	var world := int(args.get("seed", "11"))
	var runs := 0
	var total := 0.0
	var score := 0.0
	var credits := 0
	var walls := 0
	var changes := 0
	var least := 99.0
	var shifts := 0
	var near := 0
	var razor := 0
	var split := 0
	var wrecks := 0
	var loose := 0
	var seen := 0.0
	while left > 0.0:
		runs += 1
		var r := Run.new()
		r.sim_seed = world + runs
		var b := Bot.new()
		b.top = float(args.get("top", "60"))
		b.margin = float(args.get("margin", "0.45"))
		r.bot = b
		r.add_child(b)
		add_child(r)
		var states := {}
		var prev_s := r.car.road_s
		var t := 0.0
		var tick := 0
		while t < 180.0 and not r.over:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			tick += 1
			var car := r.car
			if not car.global_position.is_finite():
				fail("the car's position is not a number")
				break
			if Vector2(car.global_position.x, car.global_position.z).length() > Road.SHIFT_AT + 5.0:
				fail("drifts far from the origin")
			if absf(car.road_s - prev_s) > 2.0 and not car.wrecked:
				fail("jumps along the road", "%.2f m" % (car.road_s - prev_s))
			if car.global_position.y - (r.road.point(car.road_s, 0.0).y) < -0.6:
				fail("falls through the road", "s %.0f" % car.road_s)
			prev_s = car.road_s
			for c in r.traffic.cars:
				var was: Array = states.get(c, [TrafficCar.CRUISE, 0.0, 0.0])
				if c.state == TrafficCar.CHANGE and was[0] != TrafficCar.CHANGE:
					changes += 1
					least = minf(least, was[1])
					if was[0] != TrafficCar.SIGNAL or was[1] < 1.2:
						fail("changes lane without 1.2 s of signal", "%.2f s" % was[1])
				if c.state == TrafficCar.LOOSE and was[0] != TrafficCar.LOOSE:
					loose += 1
				states[c] = [c.state, c.signalled if c.blink_dir != 0 else 0.0]
			if tick % 30 == 0:
				seen += 0.25
				if r.traffic.wall_ahead(car.road_s + 5.0, car.road_s + 420.0, 12.0) and r.wreck_t < 0.0:
					walls += 1
					fail("a wall across all four lanes", "run %d t %.1f" % [runs, t])
				var n := r.traffic.cars.size()
				for i in n:
					var a := r.traffic.cars[i]
					if a.state == TrafficCar.LOOSE:
						continue
					for j in range(i + 1, n):
						var o := r.traffic.cars[j]
						if o.state == TrafficCar.LOOSE:
							continue
						if absf(a.s - o.s) < a.half_l + o.half_l and absf(a.u - o.u) < a.half_w + o.half_w:
							fail("two cars inside each other", "%s %s run %d t %.1f" % [a.kind, o.kind, runs, t])
					# The body must be where its driver thinks it is.
					r.road.project(a.global_position, a.s)
					var gap := maxf(absf(r.road.pr_u - a.u), absf(r.road.pr_s - a.s) * 0.2)
					if gap > 0.45 and not a.touched:
						fail("a car is off its line", "%.2f m %s" % [gap, a.kind])
		left -= t
		total += t
		score += r.score
		near += r.near_count
		razor += r.razor_count
		split += r.split_count
		if r.car.wrecked:
			wrecks += 1
			if args.has("verbose"):
				print("    ", b.last_words)
		var earned := int(r.score * 0.05)
		credits += earned
		shifts += int(r.car.odometer / Road.SHIFT_AT)
		if args.has("verbose"):
			print("  run %d  %.0f s  %.1f km  score %d  combo %d  near %d razor %d split %d  %s" % [runs, t, r.car.odometer / 1000.0, int(r.score), r.best_combo, r.near_count, r.razor_count, r.split_count, "wrecked" if r.car.wrecked else "alive"])
		r.queue_free()
		Engine.time_scale = 1.0
		await get_tree().process_frame
		await get_tree().process_frame
	print("soak: %.1f min in %d runs, %d wrecks, %d lane changes (shortest signal %.2f s), %d walls, %d recentres, %d cars knocked loose" % [total / 60.0, runs, wrecks, changes, least, walls, shifts, loose])
	print("      per minute: score %d, credits %d, near %.1f, razor %.1f, split %.1f" % [int(score / total * 60.0), int(credits / total * 60.0), near / total * 60.0, razor / total * 60.0, split / total * 60.0])
	print("soak: %d failed %s" % [bad, fails if bad else ""])
	get_tree().quit(1 if bad else 0)
