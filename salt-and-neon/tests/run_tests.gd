extends Node
## Phase 1 test runner. Every method named test_* runs in order inside a
## fresh "arena" that is freed afterwards. Tests drive characters through
## their intent fields (or real Input actions) and measure the result on the
## fixed 60 Hz physics tick.
##
## Run headless, deterministic:
##   godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
## Only some tests:   ... res://tests/run_tests.tscn -- --only=jump,swim
## Exit code is 0 when every test passes, 1 otherwise.

const CHARACTER_SCENE := preload("res://scenes/characters/character.tscn")
const CAMERA_SCENE := preload("res://scenes/camera/third_person_camera.tscn")
const NADIA := preload("res://data/characters/nadia.tres")
const CAL := preload("res://data/characters/cal.tres")
const SANDBOX_PATH := "res://scenes/levels/sandbox_phase1.tscn"
const REQUIRED_CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"jump", &"fall", &"land", &"swim_idle", &"swim"]
const TICK := 1.0 / 60.0
const FORWARD := Vector3(0, 0, 1)  # characters face +Z at yaw 0

var arena: Node3D
var _failures: PackedStringArray = []
var _notes: PackedStringArray = []


func _ready() -> void:
	await get_tree().process_frame
	var only: Array = []
	if Game.args.has("only"):
		only = Array(String(Game.args["only"]).split(","))
	var names: Array[StringName] = []
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_") and (only.is_empty() or only.any(func(s: String) -> bool: return n.contains(s))):
			names.append(StringName(n))

	var failed := 0
	var started := Time.get_ticks_msec()
	print("Running %d tests" % names.size())
	for n in names:
		_failures.clear()
		_notes.clear()
		arena = Node3D.new()
		arena.name = "Arena"
		add_child(arena)
		var t0 := Time.get_ticks_msec()
		await Callable(self, n).call()
		var ms := Time.get_ticks_msec() - t0
		arena.queue_free()
		await ticks(2)
		var notes := ("  [" + ", ".join(_notes) + "]") if not _notes.is_empty() else ""
		if _failures.is_empty():
			print("  PASS  %s (%d ms)%s" % [n, ms, notes])
		else:
			failed += 1
			print("  FAIL  %s (%d ms)%s" % [n, ms, notes])
			for f in _failures:
				print("        - " + f)
	print("%d passed, %d failed in %.1f s" % [names.size() - failed, failed, (Time.get_ticks_msec() - started) / 1000.0])
	get_tree().quit(1 if failed > 0 else 0)


#region Helpers

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func near(value: float, expected: float, tol: float, msg: String) -> void:
	if absf(value - expected) > tol:
		_failures.append("%s: got %.3f, expected %.3f ± %.3f" % [msg, value, expected, tol])


func note(text: String) -> void:
	_notes.append(text)


func _box(size: Vector3, pos: Vector3, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	body.rotation_degrees = rot_deg
	arena.add_child(body)
	return body


## A 200 x 200 m floor whose top is at y = 0.
func _floor() -> void:
	_box(Vector3(200, 1, 200), Vector3(0, -0.5, 0))


## Water whose surface centre is [param center]; optional floor [param depth] below.
func _water(center: Vector3, footprint: Vector2, depth: float, with_floor := true) -> WaterVolume:
	if with_floor:
		_box(Vector3(footprint.x + 4, 1, footprint.y + 4), center + Vector3(0, -depth - 0.5, 0))
	var w := WaterVolume.new()
	w.size = Vector3(footprint.x, depth, footprint.y)
	w.position = center
	arena.add_child(w)
	return w


func _spawn(pos: Vector3, def: CharacterDefinition = NADIA, yaw := 0.0) -> CharacterMotor:
	var c := CHARACTER_SCENE.instantiate() as CharacterMotor
	c.definition = def
	c.position = pos
	c.rotation.y = yaw
	arena.add_child(c)
	return c


func _camera(target: Node3D) -> ThirdPersonCamera:
	var rig := CAMERA_SCENE.instantiate() as ThirdPersonCamera
	rig.target = target
	arena.add_child(rig)
	rig.profile = rig.profile.duplicate()
	rig.profile.recenter_enabled = false
	return rig


static func _state(c: CharacterMotor) -> String:
	return CharacterMotor.State.keys()[c.state]

#endregion


#region Ground movement

func test_settles_on_floor() -> void:
	_floor()
	var c := _spawn(Vector3(0, 0.6, 0))
	await ticks(45)
	check(c.state == CharacterMotor.State.GROUND, "state should be GROUND, got " + _state(c))
	near(c.global_position.y, 0.0, 0.03, "feet rest on the floor")
	near(c.velocity.length(), 0.0, 0.05, "velocity at rest")
	check(c.gait == CharacterMotor.Gait.IDLE, "gait should be IDLE")


func test_gait_speeds() -> void:
	_floor()
	# [label, walk key, sprint key, stick amount]
	var cases := [["walk", true, false, 1.0], ["run", false, false, 1.0], ["sprint", false, true, 1.0], ["analog", false, false, 0.3]]
	var chars: Array[CharacterMotor] = []
	for i in cases.size():
		chars.append(_spawn(Vector3(-6 + i * 4, 0, -40)))
	await ticks(20)
	for i in cases.size():
		chars[i].want_walk = cases[i][1]
		chars[i].want_sprint = cases[i][2]
		chars[i].move_input = FORWARD * float(cases[i][3])
	await ticks(90)
	var p := chars[0].profile
	near(chars[0].get_horizontal_speed(), p.walk_speed, 0.05, "walk speed")
	near(chars[1].get_horizontal_speed(), p.run_speed, 0.05, "run speed")
	near(chars[2].get_horizontal_speed(), p.sprint_speed, 0.05, "sprint speed")
	var analog := p.walk_speed * clampf(0.3 / p.walk_input_threshold, 0.4, 1.0)
	near(chars[3].get_horizontal_speed(), analog, 0.05, "light stick tilt walks slowly")
	check(chars[0].gait == CharacterMotor.Gait.WALK, "walk gait")
	check(chars[1].gait == CharacterMotor.Gait.RUN, "run gait")
	check(chars[2].gait == CharacterMotor.Gait.SPRINT, "sprint gait")
	check(chars[3].gait == CharacterMotor.Gait.WALK, "analog gait")
	# Facing follows movement.
	near(wrapf(chars[1].facing_yaw, -PI, PI), 0.0, 0.02, "faces the move direction")
	# Stop: decelerates to rest.
	chars[1].clear_intent()
	await ticks(20)
	near(chars[1].get_horizontal_speed(), 0.0, 0.01, "stops when input is released")


func test_turn_around_keeps_control() -> void:
	_floor()
	var c := _spawn(Vector3(0, 0, -10))
	await ticks(10)
	c.move_input = FORWARD
	await ticks(60)
	c.move_input = -FORWARD
	await ticks(30)
	check(c.velocity.z < -c.profile.run_speed * 0.8, "reverses to near full speed within 0.5 s (vz=%.2f)" % c.velocity.z)
	near(absf(wrapf(c.facing_yaw, -PI, PI)), PI, 0.1, "turned to face the new direction")


func test_stamina() -> void:
	_floor()
	var c := _spawn(Vector3(0, 0, -95))
	var p := c.profile
	await ticks(10)
	c.move_input = FORWARD
	c.want_sprint = true
	var t := 0.0
	var limit := p.stamina_max / p.sprint_drain + 3.0
	while not c.exhausted and t < limit:
		await ticks(1)
		t += TICK
	check(c.exhausted, "exhausted after sprinting")
	near(t, p.stamina_max / p.sprint_drain, 0.35, "sprint lasts stamina / drain seconds")
	note("sprint lasted %.2f s" % t)
	await ticks(60)
	check(c.gait == CharacterMotor.Gait.RUN, "falls back to running while exhausted")
	near(c.get_horizontal_speed(), p.run_speed, 0.1, "running speed while exhausted")
	c.clear_intent()
	await ticks(roundi(p.stamina_regen_delay * 60.0) + 5)
	check(c.exhausted, "still exhausted below the recovery threshold")
	await ticks(roundi((p.stamina_recover_threshold / p.stamina_regen + 0.3) * 60.0))
	check(not c.exhausted, "recovered (stamina %.1f)" % c.stamina)
	check(c.can_sprint(), "can sprint again")

#endregion


#region Jumping and landing

func test_jump_height() -> void:
	_floor()
	var held := _spawn(Vector3(-2, 0, 0))
	var tapped := _spawn(Vector3(2, 0, 0))
	await ticks(20)
	held.jump_held = true
	held.request_jump()
	tapped.jump_held = false
	tapped.request_jump()
	var top_held := 0.0
	var top_tapped := 0.0
	for i in 90:
		await ticks(1)
		top_held = maxf(top_held, held.global_position.y)
		top_tapped = maxf(top_tapped, tapped.global_position.y)
	near(top_held, held.profile.jump_height, 0.06, "held jump reaches jump_height")
	check(top_tapped < held.profile.jump_height * 0.6 and top_tapped > 0.2, "tapped jump is shorter (%.2f m)" % top_tapped)
	check(held.state == CharacterMotor.State.GROUND and tapped.state == CharacterMotor.State.GROUND, "both land")
	note("apex held %.2f m, tapped %.2f m" % [top_held, top_tapped])


func test_coyote_time() -> void:
	_floor()
	_box(Vector3(12, 1, 10), Vector3(0, 2.5, -5))  # ledge top y=3, edge at z=0
	var early := _spawn(Vector3(-3, 3, -3))
	var late := _spawn(Vector3(3, 3, -3))
	var jumps := {early: 0, late: 0}
	early.jumped.connect(func() -> void: jumps[early] += 1)
	late.jumped.connect(func() -> void: jumps[late] += 1)
	await ticks(20)
	var air := {early: 0, late: 0}
	var delay := {early: 3, late: 15}  # ticks after leaving the edge
	for c: CharacterMotor in [early, late]:
		c.move_input = FORWARD
	for i in 120:
		await ticks(1)
		for c: CharacterMotor in [early, late]:
			if c.state == CharacterMotor.State.AIR:
				air[c] += 1
				if air[c] == delay[c]:
					c.request_jump()
					c.jump_held = true
	check(jumps[early] == 1, "jump 3 ticks after leaving a ledge is allowed (coyote time)")
	check(jumps[late] == 0, "jump 15 ticks after leaving a ledge is refused")


func test_jump_buffer() -> void:
	_floor()
	var c := _spawn(Vector3(0, 3, 0))
	var jumps := [0]
	c.jumped.connect(func() -> void: jumps[0] += 1)
	var asked := false
	for i in 120:
		await ticks(1)
		if not asked and c.state == CharacterMotor.State.AIR and c.velocity.y < 0.0 and c.global_position.y < 0.5:
			c.request_jump()
			c.jump_held = true
			asked = true
	check(asked, "jump requested just before landing")
	check(jumps[0] == 1, "buffered jump fires on landing (jumps=%d)" % jumps[0])


func test_hard_landing() -> void:
	_floor()
	var high := _spawn(Vector3(-2, 9, 0))
	var low := _spawn(Vector3(2, 1.5, 0))
	var landed := {}
	var speed_after := {}
	high.landed.connect(func(impact: float, hard: bool) -> void: landed[high] = [impact, hard, 0])
	low.landed.connect(func(impact: float, hard: bool) -> void: landed[low] = [impact, hard, 0])
	for i in 150:
		await ticks(1)
		for c: CharacterMotor in [high, low]:
			if landed.has(c):
				landed[c][2] += 1
				if landed[c][2] == 1:
					c.move_input = FORWARD
				elif landed[c][2] == 16:
					speed_after[c] = c.get_horizontal_speed()
	check(landed.has(high) and landed[high][1], "a 9 m drop is a hard landing")
	check(landed.has(low) and not landed[low][1], "a 1.5 m drop is a soft landing")
	if speed_after.size() == 2:
		check(speed_after[high] < high.profile.run_speed * 0.3, "hard landing slows the recovery (%.2f m/s)" % speed_after[high])
		check(speed_after[low] > low.profile.run_speed * 0.9, "soft landing runs on (%.2f m/s)" % speed_after[low])
		note("impact %.1f / %.1f m/s" % [landed[high][0], landed[low][0]])
	else:
		check(false, "both characters should have landed")

#endregion


#region Steps, stairs, slopes, platforms

func test_step_up() -> void:
	_floor()
	var heights := [0.15, 0.30, 0.45, 0.60]
	var chars: Array[CharacterMotor] = []
	var top: Array[float] = []
	for i in heights.size():
		var x := -6.0 + i * 4.0
		var h: float = heights[i]
		_box(Vector3(2.4, h, 4), Vector3(x, h * 0.5, 2))
		chars.append(_spawn(Vector3(x, 0, -1.5)))
		top.append(0.0)
	await ticks(10)
	for c in chars:
		c.move_input = FORWARD
	for t in 55:
		await ticks(1)
		for i in chars.size():
			top[i] = maxf(top[i], chars[i].global_position.y)
	var step := chars[0].profile.step_height
	for i in heights.size():
		var h: float = heights[i]
		var c := chars[i]
		if h <= step:
			check(top[i] > h - 0.02 and c.global_position.z > 0.5, "%.2f m block is climbed without jumping (top %.2f, z %.2f)" % [h, top[i], c.global_position.z])
		else:
			check(top[i] < 0.05 and c.global_position.z < 0.0, "%.2f m block blocks the character (top %.2f, z %.2f)" % [h, top[i], c.global_position.z])


func test_stairs() -> void:
	_floor()
	var rise := 0.17
	for i in 10:
		var h := rise * (i + 1)
		_box(Vector3(2.4, h, 0.3), Vector3(0, h * 0.5, 0.15 + 0.3 * i))
	_box(Vector3(2.4, 1.7, 4), Vector3(0, 0.85, 5))  # landing z 3..7
	var c := _spawn(Vector3(0, 0, -1.5))
	await ticks(10)
	c.move_input = FORWARD
	var air := 0
	var longest_air := 0
	for i in 100:
		await ticks(1)
		air = air + 1 if c.state == CharacterMotor.State.AIR else 0
		longest_air = maxi(longest_air, air)
	near(c.global_position.y, 1.7, 0.03, "reaches the top of a 10-step staircase")
	check(longest_air < 8, "stays grounded going up (longest air %d ticks)" % longest_air)
	# And back down.
	c.move_input = -FORWARD
	air = 0
	var longest_down := 0
	for i in 110:
		await ticks(1)
		air = air + 1 if c.state == CharacterMotor.State.AIR else 0
		longest_down = maxi(longest_down, air)
	near(c.global_position.y, 0.0, 0.03, "back at the bottom")
	check(longest_down < 12, "runs down the stairs without long falls (longest air %d ticks)" % longest_down)
	note("air ticks up %d, down %d" % [longest_air, longest_down])


func test_slopes() -> void:
	_floor()
	var angles := [30.0, 55.0]
	var chars: Array[CharacterMotor] = []
	var top: Array[float] = [0.0, 0.0]
	for i in angles.size():
		var x := -4.0 + i * 8.0
		_box(Vector3(3, 0.5, 12), Vector3(x, 0, 6), Vector3(-angles[i], 0, 0))  # rises toward +Z
		chars.append(_spawn(Vector3(x, 0, -3)))
	await ticks(10)
	for c in chars:
		c.move_input = FORWARD
	for t in 240:
		await ticks(1)
		for i in chars.size():
			top[i] = maxf(top[i], chars[i].global_position.y)
	check(top[0] > 3.0, "30° ramp is climbable (reached %.2f m)" % top[0])
	check(top[1] < 0.6, "55° ramp is too steep to walk up (reached %.2f m)" % top[1])


func test_moving_platform() -> void:
	_box(Vector3(40, 1, 40), Vector3(0, -6, 0))  # catch floor
	var plat := MovingPlatform.new()
	plat.travel = Vector3(6, 0, 0)
	plat.period = 6.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4, 0.4, 4)
	cs.shape = shape
	plat.add_child(cs)
	plat.position = Vector3(0, 1, 0)
	arena.add_child(plat)
	var c := _spawn(Vector3(0, 1.4, 0))
	await ticks(30)
	var x0 := c.global_position.x
	var p0 := plat.global_position.x
	await ticks(150)
	var moved := plat.global_position.x - p0
	check(c.state == CharacterMotor.State.GROUND, "still standing on the platform (" + _state(c) + ")")
	check(moved > 2.0, "platform moved (%.2f m)" % moved)
	near(c.global_position.x - x0, moved, 0.15, "rides along with the platform")

#endregion


#region Water

func test_swimming() -> void:
	_water(Vector3.ZERO, Vector2(10, 24), 3.5)
	var c := _spawn(Vector3(0, 0.5, -9))
	var p := c.profile
	var entered := [0]
	c.entered_water.connect(func() -> void: entered[0] += 1)
	await ticks(180)
	check(entered[0] == 1, "entered the water once")
	check(c.state == CharacterMotor.State.SWIM, "swimming, got " + _state(c))
	near(c.global_position.y, -p.swim_float_depth, 0.12, "floats at swim_float_depth")
	check(absf(c.velocity.y) < 0.3, "bobbing has settled (vy %.2f)" % c.velocity.y)
	c.move_input = FORWARD
	await ticks(150)
	near(c.get_horizontal_speed(), p.swim_speed, 0.08, "swim speed")
	var before := c.stamina
	c.want_sprint = true
	await ticks(120)
	near(c.get_horizontal_speed(), p.swim_sprint_speed, 0.1, "fast swim speed")
	check(c.stamina < before - 20.0, "fast swimming drains stamina (%.0f -> %.0f)" % [before, c.stamina])
	check(c.state == CharacterMotor.State.SWIM, "still swimming")


func test_wading() -> void:
	_floor()
	_water(Vector3(0, 0.6, 0), Vector2(10, 60), 0.6, false)
	var wet := _spawn(Vector3(0, 0, -25))
	var dry := _spawn(Vector3(8, 0, -25))
	await ticks(10)
	wet.move_input = FORWARD
	dry.move_input = FORWARD
	await ticks(90)
	check(wet.state == CharacterMotor.State.GROUND, "waist-deep water is waded, not swum (" + _state(wet) + ")")
	near(wet.get_horizontal_speed(), wet.profile.run_speed * wet.profile.wade_speed_factor, 0.06, "wading is slower")
	near(dry.get_horizontal_speed(), dry.profile.run_speed, 0.05, "dry land speed")


func test_climb_out_of_water() -> void:
	# Pool surface y=0 for z < 3. Left deck is 0.4 m above the water, right deck 2 m.
	_water(Vector3(0, 0, -4), Vector2(16, 14), 3.5)
	_box(Vector3(8, 3.9, 6), Vector3(-4, 0.4 - 1.95, 6))
	_box(Vector3(8, 5.5, 6), Vector3(4, 2.0 - 2.75, 6))
	var low := _spawn(Vector3(-4, -1.1, -2))
	var high := _spawn(Vector3(4, -1.1, -2))
	await ticks(60)
	var climbed := {low: false, high: false}
	for c: CharacterMotor in [low, high]:
		c.move_input = FORWARD
	for i in 360:
		await ticks(1)
		for c: CharacterMotor in [low, high]:
			if c.state == CharacterMotor.State.CLIMB_OUT:
				climbed[c] = true
			elif c.state == CharacterMotor.State.SWIM and c.global_position.z > 1.8:
				c.request_jump()
			elif climbed[c] and c.state == CharacterMotor.State.GROUND:
				c.clear_intent()
	check(climbed[low], "climbs out onto a 0.4 m ledge")
	check(low.state == CharacterMotor.State.GROUND, "standing after climbing out (" + _state(low) + ")")
	near(low.global_position.y, 0.4, 0.05, "on top of the deck")
	check(low.global_position.z > 3.0, "on the deck, not in the water")
	check(not climbed[high], "cannot climb a 2 m wall")
	check(high.state == CharacterMotor.State.SWIM, "still swimming by the high wall")

#endregion


#region Camera and input

func test_camera_collision() -> void:
	_floor()
	var c := _spawn(Vector3.ZERO)  # faces +Z, so the camera sits toward -Z
	await ticks(10)
	var rig := _camera(c)
	await frames(30)
	near(rig.get_arm_length(), rig.profile.distance, 0.05, "full arm length in the open")
	var wall := _box(Vector3(10, 6, 0.4), Vector3(0, 3, -1.4))  # face at z = -1.2
	await frames(10)
	check(rig.get_arm_length() < 1.2, "arm pulls in in front of a wall (%.2f m)" % rig.get_arm_length())
	check(rig.camera.global_position.z > -1.2 + rig.profile.probe_radius * 0.5, "camera stays on the near side of the wall (z %.2f)" % rig.camera.global_position.z)
	wall.queue_free()
	await frames(150)
	check(rig.get_arm_length() > rig.profile.distance * 0.9, "arm eases back out when the wall is gone (%.2f m)" % rig.get_arm_length())


func test_camera_stays_above_water() -> void:
	_box(Vector3(1.2, 1, 1.2), Vector3(0, -0.5, 0))  # a pillar to stand on
	_water(Vector3(0, 1.0, 0), Vector2(60, 60), 20.0, false)
	var c := _spawn(Vector3.ZERO)
	await ticks(10)
	var rig := _camera(c)
	await frames(2)
	rig.pitch = deg_to_rad(40.0)  # looking up from below the pivot
	await frames(20)
	var min_y := 1.0 + rig.profile.min_water_clearance
	check(rig.camera.global_position.y >= min_y - 0.01, "camera kept above the water (y %.2f)" % rig.camera.global_position.y)
	check(c.state == CharacterMotor.State.GROUND, "1 m of water is waded, not swum")


func test_input_map() -> void:
	var need_key := [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"walk", &"camera_shoulder_swap", &"pause", &"debug_overlay"]
	var need_pad := [&"move_forward", &"move_back", &"move_left", &"move_right", &"look_left", &"look_right", &"look_up", &"look_down", &"jump", &"sprint", &"camera_zoom_in", &"camera_zoom_out", &"camera_shoulder_swap", &"pause"]
	var all: Array = need_key.duplicate()
	for a in need_pad + [&"camera_zoom_in", &"camera_zoom_out"]:
		if not all.has(a):
			all.append(a)
	for action: StringName in all:
		if not InputMap.has_action(action):
			check(false, "missing action " + action)
			continue
		var has_key := false
		var has_pad := false
		for ev in InputMap.action_get_events(action):
			check(ev.device == -1, "%s event %s should listen to all devices" % [action, ev.as_text()])
			has_key = has_key or ev is InputEventKey or ev is InputEventMouseButton
			has_pad = has_pad or ev is InputEventJoypadButton or ev is InputEventJoypadMotion
		if need_key.has(action):
			check(has_key, action + " needs a keyboard binding")
		if need_pad.has(action):
			check(has_pad, action + " needs a gamepad binding")


func test_player_input_is_camera_relative() -> void:
	_floor()
	var c := _spawn(Vector3.ZERO)
	var rig := _camera(c)
	var pin := PlayerInput.new()
	pin.motor = c
	pin.camera = rig
	arena.add_child(pin)
	var jumps := [0]
	c.jumped.connect(func() -> void: jumps[0] += 1)
	await ticks(10)
	for yaw in [0.0, PI * 0.5, PI]:
		rig.yaw = yaw
		Input.action_press(&"move_forward")
		await ticks(2)
		var expected := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
		check(c.move_input.distance_to(expected) < 0.01, "forward at camera yaw %.0f° -> %s, got %s" % [rad_to_deg(yaw), expected, c.move_input])
		Input.action_release(&"move_forward")
	Input.action_press(&"sprint")
	await ticks(2)
	check(c.want_sprint, "sprint action sets want_sprint")
	Input.action_release(&"sprint")
	await ticks(30)
	Input.action_press(&"jump")
	await ticks(3)
	Input.action_release(&"jump")
	await ticks(3)
	check(jumps[0] == 1, "jump action makes the character jump once (got %d)" % jumps[0])
	pin.enabled = false
	await ticks(2)
	check(c.move_input == Vector3.ZERO, "disabled input clears intent")

#endregion


#region Characters and animation

func test_character_models_and_animation() -> void:
	_floor()
	var i := 0
	for def: CharacterDefinition in [NADIA, CAL]:
		var c := _spawn(Vector3(-2 + i * 4, 0, 0), def)
		i += 1
		await ticks(30)
		var vis := c.get_node(^"Visual") as CharacterVisual
		check(vis.anim_player != null and vis.anim_tree != null, def.id + ": model has animation")
		if vis.anim_player == null:
			continue
		for clip in REQUIRED_CLIPS:
			check(vis.anim_player.has_animation(clip), "%s: clip '%s'" % [def.id, clip])
		var skel: Skeleton3D = null
		for n in vis.model.find_children("*", "Skeleton3D", true, false):
			skel = n
		check(skel != null, def.id + ": has a skeleton")
		if skel == null:
			continue
		check(_pose_vs_rest(skel) > 0.2, "%s: idle pose differs from the rest pose (%.2f)" % [def.id, _pose_vs_rest(skel)])
		var head := skel.find_bone("Head")
		var head_y := (skel.global_transform * skel.get_bone_global_pose(head)).origin.y
		check(head_y > def.height * 0.8 and head_y < def.height, "%s: head height %.2f m fits a %.2f m character" % [def.id, head_y, def.height])
		c.move_input = FORWARD
		await ticks(40)
		check(float(vis.anim_tree.get(&"parameters/loco/blend_position")) > 3.0, def.id + ": locomotion blend follows speed")
		c.jump_held = true
		c.request_jump()
		await ticks(3)
		check(vis.current_state == CharacterVisual.STATE_JUMP, "%s: jump animation (%s)" % [def.id, vis.current_state])
		c.clear_intent()
		await ticks(90)
		check(vis.current_state == CharacterVisual.STATE_GROUND or vis.current_state == CharacterVisual.STATE_LAND, "%s: back on the ground (%s)" % [def.id, vis.current_state])


static func _pose_vs_rest(skel: Skeleton3D) -> float:
	var total := 0.0
	for b in skel.get_bone_count():
		var rest := skel.get_bone_rest(b).basis.get_rotation_quaternion()
		total += rest.angle_to(skel.get_bone_pose_rotation(b))
	return total

#endregion


#region Whole level

func test_sandbox_autopilot_soak() -> void:
	Game.args["autopilot"] = "true"
	var level := (load(SANDBOX_PATH) as PackedScene).instantiate()
	arena.add_child(level)
	var player: CharacterMotor = level.get(&"player")
	await ticks(60)
	check(player.state == CharacterMotor.State.GROUND, "player spawns on the ground (" + _state(player) + ")")
	var travelled := 0.0
	var prev := player.global_position
	var lowest := INF
	var states := {}
	for i in 60 * 25:
		await ticks(1)
		travelled += Vector2(player.global_position.x - prev.x, player.global_position.z - prev.z).length()
		prev = player.global_position
		lowest = minf(lowest, player.global_position.y)
		states[_state(player)] = true
	Game.args.erase("autopilot")
	check(travelled > 60.0, "autopilot keeps moving through the level (%.0f m in 25 s)" % travelled)
	check(lowest > -5.0, "never fell out of the world (lowest y %.1f)" % lowest)
	note("%.0f m, states %s" % [travelled, ",".join(states.keys())])

#endregion
