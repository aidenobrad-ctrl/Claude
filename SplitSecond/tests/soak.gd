extends Node
## Plays whole sessions with the test driver and watches the traffic's manners the entire time,
## and what happens after a crash.
##   godot --headless --fixed-fps 60 --path . res://tests/soak.tscn -- [minutes=5] [car=] [seed=]
##       [map=0..3] [lanes=2..4] [traffic=0..3] [top=m/s] [clumsy=seconds] [verbose=1]

const Bot := preload("res://tests/bot.gd")
var bad := 0
var args := {}
var fails := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# Several of these run side by side, so each keeps its own save.
	Save.path = "user://soak-%s-%s-%s-%s.json" % [args.get("seed", "11"), args.get("map", "0"), args.get("lanes", "4"), args.get("traffic", "1")]
	Save.car = args.get("car", "hoshida-raiko")
	Save.owned[Save.car] = Save.fresh(Save.car)
	_go()


func fail(what: String, detail := "") -> void:
	bad += 1
	fails[what] = int(fails.get(what, 0)) + 1
	if fails[what] <= 3:
		print("    FAIL  ", what, "  ", detail)


func _go() -> void:
	var left := float(args.get("minutes", "5")) * 60.0
	var world := int(args.get("seed", "11"))
	var lanes := int(args.get("lanes", "4"))
	# Within this much road there must always be a lane with nobody in it.
	var span := float(Traffic.OPEN[lanes]) - 1.0
	var sessions := 0
	var total := 0.0
	var credits := 0
	var walls := 0
	var passes := 0
	var close := 0
	var saves := 0
	var restarts := 0
	var loose := 0
	var combo := 0.0
	var speed := 0.0
	var crowd := 0.0
	var pace := 0.0
	var samples := 0
	var longest := 0.0
	var ghosts := 0.0
	while left > 0.0:
		sessions += 1
		var r := Run.new()
		r.sim_seed = world + sessions
		r.sim_route = [int(args.get("map", "0")), lanes, int(args.get("traffic", "1"))]
		var b := Bot.new()
		b.top = float(args.get("top", "60"))
		b.margin = float(args.get("margin", "0.45"))
		b.clumsy = float(args.get("clumsy", "0"))
		r.bot = b
		r.add_child(b)
		add_child(r)
		var home := {}
		var prev_s := r.car.road_s
		var prev_n := 0
		var still := 0.0
		var t := 0.0
		var tick := 0
		while t < minf(240.0, left):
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
			if absf(car.road_s - prev_s) > 2.0:
				fail("jumps along the road", "%.2f m" % (car.road_s - prev_s))
			if car.global_position.y - (r.road.point(car.road_s, 0.0).y) < -0.6:
				fail("falls through the road", "s %.0f" % car.road_s)
			if absf(car.road_u) > Road.half + 4.0:
				fail("leaves the road", "u %.1f" % car.road_u)
			prev_s = car.road_s
			# However it goes wrong, the car is on its way again within a few seconds.
			longest = maxf(longest, r.lost_t)
			if r.lost_t > Run.RECOVER_T + 0.1:
				fail("left out of control", "%.1f s" % r.lost_t)
			still = still + dt if car.linear_velocity.length() < 2.0 else 0.0
			if still > 8.0:
				fail("stranded", "%.1f s" % still)
				still = 0.0
			if r.restarts != prev_n:
				prev_n = r.restarts
				if not car.ghost or absf(car.speed - Run.RESTART_V) > 6.0:
					fail("a restart does not put it back rolling, as a ghost", "%.1f m/s" % car.speed)
			if car.ghost:
				ghosts += dt
				for n in car.get_colliding_bodies():
					if n is TrafficCar:
						fail("a ghost touches traffic")
			for c in r.traffic.cars:
				if c.state == TrafficCar.LOOSE:
					if home.get(c, [0, 0])[1] != -1:
						loose += 1
					home[c] = [c.lane, -1]
					continue
				# Same car, same life: it must still be in the lane it was put in.
				var was: Array = home.get(c, [c.lane, 0.0])
				if was[1] != -1 and c.age >= was[1] and was[0] != c.lane:
					fail("a car changes lane", "%d to %d" % [was[0], c.lane])
				home[c] = [c.lane, c.age]
			if tick % 30 == 0:
				samples += 1
				speed += car.speed
				crowd += r.traffic.cars.size() / (r.traffic.ahead_m + Traffic.BEHIND) * 1000.0
				for c in r.traffic.cars:
					pace += c.v / r.traffic.cars.size()
				if r.traffic.wall_ahead(car.road_s + 5.0, car.road_s + 420.0, span):
					walls += 1
					fail("every lane is blocked", "session %d t %.1f" % [sessions, t])
				var n := r.traffic.cars.size()
				for i in n:
					var a := r.traffic.cars[i]
					if i > 0 and r.traffic.cars[i - 1].s > a.s + 3.0:
						fail("the traffic list is out of order", "%.1f" % (r.traffic.cars[i - 1].s - a.s))
					if a.state == TrafficCar.LOOSE:
						continue
					if absf(a.u - Road.lane_u(a.lane)) > 0.3:
						fail("a car wanders out of its lane", "%.2f m" % (a.u - Road.lane_u(a.lane)))
					for j in range(i + 1, n):
						var o := r.traffic.cars[j]
						if o.state == TrafficCar.LOOSE:
							continue
						if absf(a.s - o.s) < a.half_l + o.half_l and absf(a.u - o.u) < a.half_w + o.half_w:
							fail("two cars inside each other", "%s %s session %d t %.1f" % [a.kind, o.kind, sessions, t])
					# The body must be where its driver thinks it is.
					r.road.project(a.global_position, a.s)
					var gap := maxf(absf(r.road.pr_u - a.u), absf(r.road.pr_s - a.s) * 0.2)
					if gap > 0.45 and not a.touched:
						fail("a car is off its line", "%.2f m %s" % [gap, a.kind])
			if args.has("verbose") and tick % 1200 == 0:
				print("    t %.0f  %d km/h  score %d  x%.1f  %d cars  %s" % [t, int(car.speed * 3.6), int(r.score), r.combo, r.traffic.cars.size(), b.last_words])
		left -= t
		total += t
		r._bank(true)
		credits += r.earned
		passes += r.passes
		close += r.close_count
		saves += r.saves
		restarts += r.restarts
		combo = maxf(combo, r.best_combo)
		r.queue_free()
		Engine.time_scale = 1.0
		await get_tree().process_frame
		await get_tree().process_frame
	var mins := total / 60.0
	print("soak: %s, %d lanes, %s traffic: %.1f min, %d km/h, %.0f cars/km at %d km/h" % [Places.ALL[int(args.get("map", "0"))]["name"], lanes, Traffic.LEVELS[int(args.get("traffic", "1"))]["name"], mins, int(speed / samples * 3.6), crowd / samples, int(pace / samples * 3.6)])
	print("      per minute: %d credits, %.1f passes, %.1f close  |  top combo x%.1f, %d saves, %d restarts, longest slide %.1f s, %d knocked loose, %d walls" % [int(credits / mins), passes / mins, close / mins, combo, saves, restarts, longest, loose, walls])
	if args.has("clumsy") and saves + restarts == 0:
		fail("being clumsy should get it into trouble")
	print("soak: %d failed %s" % [bad, fails if bad else ""])
	get_tree().quit(1 if bad else 0)
