class_name Run
extends Node3D
## One session on the road: builds the night, turns every pass into points, bends time, and
## looks after the car when it all goes wrong. Nothing ends a run. Lose control and there are a
## few seconds to save it; fail, and the car is put back as a ghost to have another go.

signal leave
signal again

const CLOSE := 1.35               # metres of air beside a car: this near charges SPLIT
const RAZOR := 0.55
const WIDE := 2.7                 # further away than this a pass earns the least
const THREAD := 4.4               # air on the far side when cutting between two cars a lane apart
const THREAD_T := 0.7
const MIN_CLOSING := 7.0          # m/s faster than the car being passed
const COMBO_MAX := 10.0
const FOCUS_MIN := 0.25
const FOCUS_DRAIN := 0.26         # per real second
const SLOW := 0.32
const RECOVER_T := 5.0            # seconds to save it after losing control
const GHOST_T := 5.0              # seconds traffic passes through the car after a restart
const RESTART_V := 30.0

var road: Road
var car: PlayerCar
var traffic: Traffic
var cam: CameraRig
var fx: Effects
var hud: Hud
var pad: TouchPad

var score := 0.0
var paid := 0                      # how much of the score has already been turned into credits
var combo := 1.0                   # the combo multiplier
var best_combo := 1.0
var combo_t := 0.0
var combo_len := 4.0               # seconds a combo holds before it drains, longer on emptier roads
var pay := 1.0                     # what this road's lane count is worth
var focus := 0.0
var bending := false
var passes := 0
var close_count := 0
var razor_count := 0
var split_count := 0
var top_speed := 0.0
var run_time := 0.0
var from_m := 0.0                  # odometer when this go started
var clock := 0.0
var real := 0.0
var over := false
var hit_sum := 0.0
var hit_at := -10.0
var last_pass_t := -10.0
var last_pass_side := 0.0
var last_pass_gap := 99.0
var lost_t := 0.0                  # how long the car has been out of control
var fine_t := 0.0
var still_t := 0.0
var roof_t := 0.0
var ghost_t := 0.0
var saves := 0
var restarts := 0
var best_go := 0                   # the best score of this session, and what it has earned
var earned := 0
var new_best := false
var hints := 0                     # how many first-run tips have been shown
var moved := false
var sim_seed := 0
var sim_route: Array = []          # tests: [place, lanes, traffic level]
var bot: Node                      # tests hang a driver here


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var world_seed := sim_seed if sim_seed != 0 else int(Time.get_unix_time_from_system()) ^ randi()
	var route: Array = sim_route if sim_route.size() == 3 else [Save.opt("map"), Save.opt("lanes"), Save.opt("traffic")]
	add_child(Night.outside(route[0]))
	road = Road.new()
	add_child(road)
	road.build(world_seed, route[0], route[1])
	pay = float(Places.LANE_PAY[Road.lanes])
	car = PlayerCar.new()
	var id := Save.car
	var g := Save.garage(id)
	car.setup(id, g["levels"], road)
	add_child(car)
	car.visual.setup(id, Color(str(g["paint"])), Color(str(g["glow"])), true)
	car.place(6.0, Road.lane_u(1), 27.0)
	car.hit.connect(_on_hit)
	car.shifted.connect(_on_shift)
	car.blow_off.connect(func(k: float) -> void: Sfx.shot("psh", 0.16 + 0.26 * k))
	traffic = Traffic.new()
	add_child(traffic)
	traffic.build(road, car, world_seed, route[2])
	combo_len = clampf(160.0 / traffic.density(Traffic.FILL * 0.5), 3.0, 8.0)
	fx = Effects.new()
	add_child(fx)
	cam = CameraRig.new()
	cam.car = car
	cam.mode = int(Save.opt("camera"))
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	hud.run = self
	add_child(hud)
	pad = hud.pad
	Save.changed.connect(_options)
	_options()
	Sfx.voice = int(Catalog.CARS[id]["voice"])
	Sfx.redline = car.redline
	Sfx.engine_on = true
	road.publish(car.road_s, 0.0)
	print("split second: on ", Places.route_name(Road.place, Road.lanes), ", ", traffic.level["name"])
	hud.callout(Road.look["name"], "%d LANES   %s TRAFFIC" % [Road.lanes, traffic.level["name"]], Ui.WHITE, 0.62, 2.4)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Sfx.silence()


func _options() -> void:
	car.assist = bool(Save.opt("assist"))
	car.sensitivity = float(Save.opt("steer_sens"))


func go_back() -> void:
	if over:
		leave.emit()
	else:
		hud.toggle_pause()


func _physics_process(dt: float) -> void:
	clock += dt
	if over:
		# The results are up: roll to a halt behind them.
		car.in_steer = 0.0
		car.in_gas = 0.0
		car.in_hand = false
		car.in_brake = 0.35
	elif bot:
		bot.call("drive", self, dt)
	else:
		pad.read(car)
	if not over:
		_read_traffic()
		_control(dt)
	road.advance(car.road_s)
	# Floating origin: before positions grow large enough to lose precision, slide the whole
	# world back to the middle within a single physics step.
	var p := car.global_position
	if Vector2(p.x, p.z).length() > Road.SHIFT_AT:
		recentre(p)


func recentre(offset: Vector3) -> void:
	road.shift(offset)
	traffic.shift(offset)
	car.global_position -= offset
	cam.global_position -= offset
	reset_physics_interpolation()


func _process(delta: float) -> void:
	var rdt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	real += rdt
	road.publish(car.road_s, clock)
	fx.update(car, delta)
	_time(rdt)
	if not over:
		_score(delta, rdt)
		if not moved and car.odometer > 100.0:
			moved = true
			print("split second: driven 100 m, ", Engine.get_frames_per_second(), " fps")
		if Save.runs < 3 and hints < 2 and lost_t == 0.0 and not car.ghost:
			_hint()
	_sound()
	hud.refresh(rdt)


## New players get two tips: what scores, and what the SPLIT button is for.
func _hint() -> void:
	if hints == 0 and run_time > 4.0:
		hints = 1
		hud.callout("CUT IT CLOSE", "THE TIGHTER THE PASS, THE MORE IT PAYS", Ui.WHITE, 0.62, 2.8)
	elif hints == 1 and focus >= FOCUS_MIN and combo_t < combo_len - 1.2:
		hints = 2
		hud.callout("SPLIT IS CHARGED", "TAP IT TO SLOW TIME", Ui.CYAN, 0.62, 2.8)


func kmh() -> float:
	return absf(car.speed) * 3.6


## What speed does to every pass: x1 at 100 km/h, x2 at 200, x3 at 300.
func speed_mult() -> float:
	return clampf(kmh() / 100.0, 0.5, 5.0)


func multiplier() -> float:
	return speed_mult() * combo * (2.0 if bending else 1.0)


func _score(delta: float, rdt: float) -> void:
	run_time += delta
	top_speed = maxf(top_speed, car.speed)
	if car.drifting > 0.8 and absf(car.slip_angle) > 0.16 and car.speed > 14.0 and lost_t == 0.0 and not car.ghost:
		_win(delta * 45.0 * combo * (2.0 if bending else 1.0))
	if combo > 1.0:
		var t := delta if bending else rdt
		combo_t -= t
		if combo_t <= 0.0:
			combo = maxf(1.0, combo - (0.6 + 0.5 * combo) * t)


func _win(points: float) -> void:
	score += points
	hud.gain(points)


func _time(rdt: float) -> void:
	var want := 1.0
	if bending:
		focus -= FOCUS_DRAIN * rdt
		if focus <= 0.0:
			focus = 0.0
			end_focus()
		want = SLOW
	cam.focus = lerpf(cam.focus, 1.0 if bending else 0.0, 1.0 - exp(-rdt * 6.0))
	Engine.time_scale = move_toward(Engine.time_scale, want, rdt * (4.5 if want < Engine.time_scale else 2.2))


func use_focus() -> void:
	if bending:
		end_focus()
	elif focus >= FOCUS_MIN and not over:
		bending = true
		Sfx.shot("focus", 0.75)
		buzz(30, 0.5)
	else:
		hud.nudge_focus()


func end_focus() -> void:
	bending = false


func _read_traffic() -> void:
	var f := Road.forward(car.road_heading)
	var r := Vector3(-f.z, 0, f.x)
	var here := car.global_position
	var nose := -car.global_transform.basis.z
	var cross_w := absf(nose.dot(r))
	var hw := float(car.meta["width"]) * 0.5
	var hl := float(car.meta["length"]) * 0.5
	var half := hw * sqrt(maxf(1.0 - cross_w * cross_w, 0.0)) + hl * cross_w
	for c in traffic.cars:
		var ds := c.s - car.road_s
		if ds > 40.0 or ds < -24.0:
			if c.passed and ds > 40.0:
				c.passed = false
				c.side_gap = 99.0
				c.overlapped = false
			continue
		if c.passed or c.state == TrafficCar.LOOSE:
			continue
		var d := c.global_position - here
		var along := d.dot(f) - c.z_mid
		var lat := d.dot(r)
		if absf(along) < c.half_l + hl:
			c.overlapped = true
			c.side_gap = minf(c.side_gap, absf(lat) - c.half_w - half)
		if c.overlapped and along < 0.0:
			c.passed = true
			if not c.touched and car.speed - c.v > MIN_CLOSING:
				_passed(c, lat)


## Every pass pays, more the closer it is: points x speed x combo.
func _passed(c: TrafficCar, lat: float) -> void:
	var gap := maxf(c.side_gap, 0.0)
	var side := signf(lat)
	Sfx.shot("whoosh", clampf(0.95 - gap * 0.22, 0.15, 0.9) * clampf(car.speed / 60.0, 0.4, 1.1), side * 0.7, randf_range(0.9, 1.12))
	if car.ghost or lost_t > 0.0:
		return
	# Between two cars, one on each side, at least one of them close: that is threading a gap.
	var both := clock - last_pass_t < THREAD_T and side != last_pass_side and minf(gap, last_pass_gap) <= CLOSE and maxf(gap, last_pass_gap) <= THREAD
	last_pass_t = clock if not both else -10.0
	last_pass_side = side
	last_pass_gap = gap
	passes += 1
	var points := lerpf(100.0, 14.0, smoothstep(0.25, WIDE, gap))
	var step := 0.04
	if gap <= RAZOR:
		step = 0.40
		razor_count += 1
	elif gap <= CLOSE:
		step = 0.25
	elif gap <= WIDE:
		step = 0.10
	if both:
		points += 80.0
		step += 0.35
		split_count += 1
	if gap <= CLOSE or both:
		close_count += 1
		if not bending:
			focus = minf(1.0, focus + (0.34 if both else (0.20 if gap <= RAZOR else 0.11)))
		buzz(45 if both else (30 if gap <= RAZOR else 14), 0.7 if both else (0.55 if gap <= RAZOR else 0.3))
		Sfx.shot("chime", 0.15, side * 0.3, pow(2.0, minf(combo * 2.4, 24.0) / 12.0) * 0.8)
	combo = minf(combo + step, COMBO_MAX)
	best_combo = maxf(best_combo, combo)
	combo_t = combo_len
	_win(points * multiplier() * pay)


func _on_shift(up: bool, revs: float) -> void:
	if up and revs > 0.7:
		Sfx.shot("pop", 0.30)
	if up and cam.mode != CameraRig.CHASE:
		cam.shake(0.10)


func _on_hit(dv: float, other: Node, dir: Vector3) -> void:
	if over:
		return
	# One blow can take several ticks to land, so hits add up; but the total fades fast, or
	# leaning on the barrier would slowly count as a crash.
	var since := clock - hit_at
	var fresh := since > 0.25
	hit_sum = hit_sum * exp(-since / 0.05) + dv
	hit_at = clock
	# dir is the way the car was pushed, so the blow landed on the opposite side.
	var half := Vector3(float(car.meta["width"]) * 0.5, 0.5, float(car.meta["length"]) * 0.5)
	var local := car.global_transform.basis.inverse() * -dir
	var point := car.global_transform * Vector3(clampf(local.x * 3.0, -1.0, 1.0) * half.x, 0.55, clampf(local.z * 2.4, -1.0, 1.0) * half.z)
	var t := other as TrafficCar
	if t:
		t.touched = true
		var kick := (t.linear_velocity - t.cmd_v).length()
		if kick > 4.2 or dv > 4.6 or t.state == TrafficCar.LOOSE:
			var first := t.state != TrafficCar.LOOSE
			t.cut_loose()
			if first and hit_sum > 3.0:
				# The nose digs under: some of the blow goes into lifting and tumbling the car.
				var power := clampf(hit_sum, 0.0, 26.0)
				t.apply_central_impulse(Vector3.UP * t.mass * power * 0.16)
				var side := signf((t.global_position - car.global_position).dot(car.global_transform.basis.x))
				t.apply_torque_impulse((-car.global_transform.basis.z * side * 0.55 + Vector3.UP * -side * 0.5 + car.global_transform.basis.x * -0.35) * t.mass * power * 0.10)
				fx.burst(point, car.linear_velocity)
			t.add_dent(point, dv * 0.03)
		fx.spark_at(point, car.linear_velocity, 0.18)
	else:
		fx.spark_at(point, car.linear_velocity, 0.10)
	# A hard one shakes the car loose for a moment: less grip and no aids until it is caught.
	if hit_sum > 3.5:
		car.daze = maxf(car.daze, clampf((hit_sum - 2.5) / (9.0 if t else 12.0), 0.0, 1.0))
	if dv > 2.5:
		car.visual.add_dent(point, dv * 0.022)
	Sfx.scrape = 1.0
	if fresh or dv > 1.5:
		Sfx.shot("thud", clampf(0.25 + dv * 0.09, 0.25, 0.9))
		if hit_sum > 8.0:
			Sfx.shot("crash", clampf(hit_sum * 0.055, 0.4, 1.0))
		cam.shake(clampf(0.22 + dv * 0.07, 0.2, 0.9))
		buzz(int(clampf(30.0 + dv * 18.0, 30.0, 220.0)), clampf(0.4 + dv * 0.1, 0.4, 1.0))
	if combo > 1.0:
		combo = 1.0
		combo_t = 0.0
		hud.combo_gone()


## Watches for a car that is out of control: sideways or backwards, off its wheels, or stopped.
## The driver has RECOVER_T seconds to get it pointing down the road and rolling again.
func _control(dt: float) -> void:
	var b := car.global_transform.basis
	var facing := (-b.z).dot(Road.forward(car.road_heading))
	var over_it := b.y.y < 0.5
	still_t = still_t + dt if absf(car.speed) < 2.0 and car.in_gas > 0.3 else 0.0
	roof_t = roof_t + dt if over_it else 0.0
	if facing < 0.78 or over_it or still_t > 1.0:
		lost_t += dt
		fine_t = 0.0
	elif lost_t > 0.0:
		lost_t += dt
		fine_t += dt
		if fine_t > 0.35 and car.speed > 4.0 and car.grounded > 2:
			if lost_t > 1.0 and not car.ghost:
				saves += 1
				hud.saved()
			lost_t = 0.0
	if lost_t > RECOVER_T or roof_t > 1.8 or _off_road():
		restart()
	if car.ghost:
		ghost_t -= dt
		# It turns solid once the time is up and there is no car in the same place.
		if ghost_t <= 0.0 and _alone():
			car.set_ghost(false)
			from_m = car.odometer
			Sfx.shot("tick", 0.6)
			buzz(20, 0.4)


## Backed up to where the road behind has been taken away, or somehow under it.
func _off_road() -> bool:
	return car.road_s < road.first() + 30.0 or car.global_position.y < road.point(car.road_s, 0.0).y - 5.0


func _alone() -> bool:
	var hw := float(car.meta["width"]) * 0.5
	var hl := float(car.meta["length"]) * 0.5
	for c in traffic.cars:
		if absf(c.s - car.road_s) < c.half_l + hl + 1.5 and absf(c.u - car.road_u) < c.half_w + hw + 0.4:
			return false
	return true


## Banks the go that just ended and starts another where the car stands, in the emptiest lane.
func restart() -> void:
	_bank(true)
	restarts += 1
	score = 0.0
	paid = 0
	combo = 1.0
	combo_t = 0.0
	focus = 0.0
	run_time = 0.0
	end_focus()
	lost_t = 0.0
	still_t = 0.0
	roof_t = 0.0
	var pick := 0
	var room := -1.0
	for lane in Road.lanes:
		var free := 400.0
		for c in traffic.cars:
			if Road.lane_of(c.u) == lane and c.s > car.road_s - 6.0:
				free = minf(free, c.s - car.road_s)
		if free > room:
			room = free
			pick = lane
	car.place(maxf(car.road_s, road.first() + 40.0), Road.lane_u(pick), RESTART_V)
	car.visual.clear_dents()
	car.set_ghost(true)
	ghost_t = GHOST_T
	from_m = car.odometer
	cam.settled = false
	hud.blink()


## Turns the score so far into credits. Safe to call again and again as the score grows.
func _bank(done: bool) -> void:
	var points := int(score)
	if points > Save.best_score:
		new_best = true
	earned += Save.bank(points, paid, best_combo, top_speed, car.odometer - from_m, done)
	paid = points
	best_go = maxi(best_go, points)


## Ends the session, keeping the score, and shows how it went.
func finish() -> void:
	if over:
		return
	over = true
	end_focus()
	_bank(true)
	car.set_ghost(true)
	hud.show_results()


func buzz(ms: int, strength: float) -> void:
	if bool(Save.opt("haptics")) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(strength, 0.05, 1.0))


func _sound() -> void:
	Sfx.rpm = car.rpm
	Sfx.engine_load = car.throttle * (0.25 if car.shift_t > 0.0 else 1.0)
	Sfx.boost = car.boost
	Sfx.speed = car.linear_velocity.length()
	Sfx.slide = car.squeal
	Sfx.scrape = maxf(0.0, Sfx.scrape - get_process_delta_time() * 5.0)
	Sfx.pace = Engine.time_scale


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if OS.has_feature("mobile") and hud and not over:
			# Android may close the game while it is away, so what has been earned is paid now.
			_bank(false)
			if not get_tree().paused:
				hud.toggle_pause()
