class_name Run
extends Node3D
## One run: builds the night, reads the traffic for near misses, keeps the combo, bends time,
## and stages the crash.

signal leave
signal again

const NEAR := 1.35                # metres of air between the cars
const RAZOR := 0.55
const THREAD := 4.4                # air on the far side when cutting between two cars a lane apart
const THREAD_T := 0.7
const MIN_CLOSING := 7.0          # m/s faster than the car being passed
const FOCUS_MIN := 0.25
const FOCUS_DRAIN := 0.26         # per real second
const SLOW := 0.32
const SHOTS := {"near": 0.11, "razor": 0.20, "split": 0.34}

var road: Road
var car: PlayerCar
var traffic: Traffic
var cam: CameraRig
var fx: Effects
var hud: Hud
var pad: TouchPad

var score := 0.0
var combo := 0
var best_combo := 0
var combo_t := 0.0
var combo_len := 4.5
var focus := 0.0
var bending := false
var near_count := 0
var razor_count := 0
var split_count := 0
var top_speed := 0.0
var run_time := 0.0
var clock := 0.0
var real := 0.0
var over := false
var wreck_t := -1.0
var hit_sum := 0.0
var hit_at := -10.0
var last_pass_t := -10.0
var last_pass_side := 0.0
var last_pass_gap := 99.0
var stuck_t := 0.0
var drift_t := 0.0
var hints := 0                     # how many first-run tips have been shown
var moved := false
var sim_seed := 0
var bot: Node                     # tests hang a driver here


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var world_seed := sim_seed if sim_seed != 0 else int(Time.get_unix_time_from_system()) ^ randi()
	add_child(Night.city())
	road = Road.new()
	add_child(road)
	road.build(world_seed)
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
	traffic.build(road, car, world_seed)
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
	if not car.wrecked:
		if bot:
			bot.call("drive", self, dt)
		else:
			pad.read(car)
	_read_traffic(dt)
	if not car.wrecked:
		_watch_stuck(dt)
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
		if Save.runs < 3 and hints < 2 and not car.wrecked:
			_hint()
	_sound()
	hud.refresh(rdt)


## New players get two tips: what scores, and what the SPLIT button is for.
func _hint() -> void:
	if hints == 0 and run_time > 2.5:
		hints = 1
		hud.callout("CUT IT CLOSE", "PASS TRAFFIC WITH INCHES TO SPARE", Ui.BLUE, 0.85, 2.6)
	elif hints == 1 and focus >= FOCUS_MIN and combo_t < combo_len - 1.2:
		hints = 2
		hud.callout("SPLIT IS CHARGED", "TAP IT TO SLOW TIME", Ui.CYAN, 0.85, 2.6)


func kmh() -> float:
	return absf(car.speed) * 3.6


func multiplier() -> float:
	return minf(1.0 + combo * 0.25, 12.0)


## How much of a score a given speed is worth: 1 at 100 km/h, 2.8 at 200.
func flow() -> float:
	return pow(kmh() / 100.0, 1.5)


func _score(delta: float, rdt: float) -> void:
	run_time += delta
	top_speed = maxf(top_speed, car.speed)
	if kmh() > 80.0:
		score += delta * 14.0 * flow() * multiplier() * (2.0 if bending else 1.0)
	if car.drifting > 0.8 and absf(car.slip_angle) > 0.16 and car.speed > 14.0:
		drift_t += delta
		score += delta * 160.0 * multiplier()
		if drift_t > 0.7:
			hud.hold_callout("DRIFT", "+%d" % int(drift_t * 160.0 * multiplier()))
	elif drift_t > 0.0:
		if drift_t > 0.7:
			focus = minf(1.0, focus + drift_t * 0.05)
		drift_t = 0.0
	if combo > 0:
		combo_t -= delta if bending else rdt
		if combo_t <= 0.0:
			combo = 0
			hud.combo_lost(false)


func _time(rdt: float) -> void:
	var want := 1.0
	if wreck_t >= 0.0:
		wreck_t += rdt
		want = 0.14 if wreck_t < 1.5 else lerpf(0.14, 0.75, smoothstep(1.5, 2.6, wreck_t))
		cam.crash = lerpf(cam.crash, 1.0, 1.0 - exp(-rdt * 2.6))
		cam.crash_yaw += rdt * 0.32
		Engine.time_scale = move_toward(Engine.time_scale, want, rdt * 9.0)
		if wreck_t > 3.3 and not over:
			finish()
		return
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
	elif focus >= FOCUS_MIN and not car.wrecked and not over:
		bending = true
		Sfx.shot("focus", 0.75)
		buzz(30, 0.5)
		hud.callout("SPLIT SECOND", "TIME BENT  -  POINTS x2", Ui.CYAN, 1.0)
	else:
		hud.nudge_focus()


func end_focus() -> void:
	bending = false


func _read_traffic(_dt: float) -> void:
	if car.wrecked:
		return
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


func _passed(c: TrafficCar, lat: float) -> void:
	var gap := maxf(c.side_gap, 0.0)
	var side := signf(lat)
	Sfx.shot("whoosh", clampf(0.95 - gap * 0.22, 0.15, 0.9) * clampf(car.speed / 60.0, 0.4, 1.1), side * 0.7, randf_range(0.9, 1.12))
	# Between two cars, one on each side, at least one of them close: that is threading a gap.
	var both := clock - last_pass_t < THREAD_T and side != last_pass_side and minf(gap, last_pass_gap) <= NEAR and maxf(gap, last_pass_gap) <= THREAD
	last_pass_t = clock if not both else -10.0
	last_pass_side = side
	last_pass_gap = gap
	if gap > NEAR and not both:
		score += 40.0 * flow() * multiplier()
		return
	var bonus := 2.0 if bending else 1.0
	var kind := "near"
	var points := 200.0
	var steps := 1
	if both:
		kind = "split"
		points = 900.0
		steps = 3
		split_count += 1
	elif gap < RAZOR:
		kind = "razor"
		points = 480.0
		steps = 2
		razor_count += 1
	else:
		near_count += 1
	combo += steps
	best_combo = maxi(best_combo, combo)
	combo_len = maxf(4.8 - combo * 0.05, 3.0)
	combo_t = combo_len
	var won := points * flow() * multiplier() * bonus
	score += won
	if not bending:
		focus = minf(1.0, focus + float(SHOTS[kind]))
	var cm := int(round(gap * 100.0))
	var note := "+%s   %d CM" % [Ui.commas(int(won)), cm]
	match kind:
		"split":
			hud.callout("THREADED THE GAP", note, Ui.CYAN, 1.15)
			buzz(45, 0.8)
		"razor":
			hud.callout("RAZOR CUT", note, Ui.CYAN, 1.0)
			buzz(32, 0.6)
		_:
			hud.callout("NEAR MISS", note, Ui.BLUE, 0.85)
			buzz(16, 0.35)
	Sfx.shot("chime", 0.22, side * 0.3, pow(2.0, minf(combo, 24.0) / 12.0) * 0.8)
	hud.pulse(0.5 if kind == "near" else 1.0)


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
	if car.wrecked:
		if dv > 2.0:
			Sfx.shot("thud", clampf(dv * 0.06, 0.2, 0.9))
			cam.shake(0.25)
		return
	var fatal := 7.5 if t else 10.5
	if hit_sum > fatal:
		wreck(dv, point)
		return
	Sfx.scrape = 1.0
	if fresh or dv > 1.5:
		Sfx.shot("thud", clampf(0.25 + dv * 0.09, 0.25, 0.9))
		cam.shake(clampf(0.22 + dv * 0.07, 0.2, 0.75))
		buzz(int(clampf(30.0 + dv * 18.0, 30.0, 160.0)), clampf(0.4 + dv * 0.1, 0.4, 1.0))
	if combo > 0:
		combo = 0
		combo_t = 0.0
		hud.combo_lost(true)
	elif fresh:
		hud.callout("SCRAPE" if dv < 2.5 else "CONTACT", "", Ui.RED, 0.7)


func wreck(dv: float, point: Vector3) -> void:
	if car.wrecked:
		return
	car.wrecked = true
	car.grip_scale = 0.55
	car.angular_damp = 0.2
	bending = false
	focus = 0.0
	combo = 0
	wreck_t = 0.0
	# The car's own share of the drama: it lifts and slews rather than stopping dead.
	var spin := signf(car.angular_velocity.y) if absf(car.angular_velocity.y) > 0.2 else (1.0 if randf() > 0.5 else -1.0)
	car.apply_central_impulse(Vector3.UP * car.mass * clampf(dv * 0.10, 0.8, 2.6))
	car.apply_torque_impulse(Vector3.UP * spin * car.izz * clampf(dv * 0.10, 0.8, 2.6))
	var local := car.global_transform.affine_inverse() * point
	car.visual.set_dents([Vector4(local.x, 0.55, local.z, clampf(dv * 0.022, 0.16, 0.42)), Vector4(local.x * 0.2, 0.7, local.z * 0.95, 0.16), Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	car.visual.set_brake(1.0)
	fx.burst(point, car.linear_velocity)
	fx.spark_at(point, car.linear_velocity, 0.5)
	cam.crash_yaw = 0.5 * spin
	cam.shake(1.0)
	Sfx.shot("crash", 1.1)
	buzz(420, 1.0)
	hud.callout("WRECKED", "", Ui.RED, 1.3)
	hud.danger = 1.0


func finish() -> void:
	over = true
	var earned := Save.bank(int(score), best_combo, top_speed, car.odometer)
	hud.show_results(earned)


## Ends the run by choice, keeping the score.
func retire() -> void:
	if not over:
		over = true
		Save.bank(int(score), best_combo, top_speed, car.odometer)
	leave.emit()


func buzz(ms: int, strength: float) -> void:
	if bool(Save.opt("haptics")) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(strength, 0.05, 1.0))


func _sound() -> void:
	Sfx.rpm = car.rpm
	Sfx.engine_load = car.throttle * (0.25 if car.shift_t > 0.0 else 1.0)
	Sfx.boost = car.boost
	Sfx.speed = car.linear_velocity.length()
	Sfx.slide = car.slide
	Sfx.scrape = maxf(0.0, Sfx.scrape - get_process_delta_time() * 5.0)
	Sfx.pace = Engine.time_scale


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if OS.has_feature("mobile") and hud and not over and wreck_t < 0.0 and not get_tree().paused:
			hud.toggle_pause()


func _watch_stuck(dt: float) -> void:
	var f := Road.forward(car.road_heading)
	var wrong := (-car.global_transform.basis.z).dot(f) < -0.2 or car.global_transform.basis.y.y < 0.35 or car.grounded == 0
	if (absf(car.speed) < 1.5 and car.in_gas > 0.3) or wrong:
		stuck_t += dt
	else:
		stuck_t = 0.0
	if stuck_t > 2.6:
		stuck_t = 0.0
		var lane := 0
		for l in 4:
			if traffic.lane_free(l, car.road_s, 30.0, 40.0, null):
				lane = l
				break
		car.place(car.road_s, Road.lane_u(lane), 15.0)
		cam.settled = false
