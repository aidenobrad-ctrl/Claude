class_name CharacterMotor
extends CharacterBody3D
## Kinematic on-foot movement shared by the player and, later, AI pedestrians
## and the partner. A controller (PlayerInput, AI) writes the intent fields
## every physics tick; the motor resolves states, stamina, steps, swimming
## and climbing out of water.
##
## The body never rotates: the capsule stays upright and [member facing_yaw]
## tells the visual which way to face (model front is +Z, Godot's
## Vector3.MODEL_FRONT).

signal state_changed(previous: State, current: State)
signal jumped
signal landed(impact_speed: float, hard: bool)
## Emitted after an automatic step-up, with the height climbed.
signal stepped(height: float)
signal entered_water
signal exited_water

enum State { GROUND, AIR, SWIM, CLIMB_OUT }
enum Gait { IDLE, WALK, RUN, SPRINT }

@export var definition: CharacterDefinition
## Optional per-instance override of the definition's movement profile.
@export var profile_override: MovementProfile

#region Intent, written by a controller every physics tick
## Desired move direction in world space (y ignored), length 0..1 = analog amount.
var move_input := Vector3.ZERO
var want_sprint := false
var want_walk := false
var jump_held := false
#endregion

var profile: MovementProfile
var state: State = State.AIR
var gait: Gait = Gait.IDLE
var stamina := 100.0
var exhausted := false
## Yaw (radians) the character faces; 0 faces +Z.
var facing_yaw := 0.0
## Height of the water under the character, or -INF on dry land.
var water_surface := -INF
## How deep the feet are below the water surface (negative when above it).
var submersion := -INF
## Seconds spent airborne in the current jump/fall.
var air_time := 0.0

var _gravity := 9.8
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_cooldown := 0.0
var _regen_wait := 0.0
var _recovery := 0.0
var _climb_t := 0.0
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _test_collision := KinematicCollision3D.new()

@onready var collision_shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	if profile_override:
		profile = profile_override
	elif definition and definition.movement:
		profile = definition.movement
	else:
		profile = MovementProfile.new()
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * profile.gravity_scale
	stamina = profile.stamina_max
	floor_max_angle = deg_to_rad(profile.max_slope_degrees)
	floor_snap_length = profile.floor_snap
	floor_constant_speed = true
	collision_layer = Layers.CHARACTERS
	collision_mask = Layers.ENVIRONMENT | Layers.CHARACTERS
	_apply_body_size()
	# The scene may place the character rotated; turn that into facing.
	facing_yaw = rotation.y
	rotation = Vector3.ZERO


func _apply_body_size() -> void:
	if definition == null:
		return
	var capsule := CapsuleShape3D.new()
	capsule.radius = definition.capsule_radius
	capsule.height = definition.height
	collision_shape.shape = capsule
	collision_shape.position = Vector3(0.0, definition.height * 0.5, 0.0)


#region Public API

func request_jump() -> void:
	_jump_buffer = profile.jump_buffer


func clear_intent() -> void:
	move_input = Vector3.ZERO
	want_sprint = false
	want_walk = false
	jump_held = false


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_facing_direction() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, cos(facing_yaw))


func is_swimming() -> bool:
	return state == State.SWIM


func can_sprint() -> bool:
	return not exhausted and stamina > 0.0


## Instantly move the character (spawns, respawns, tests).
func teleport(where: Vector3, yaw: float = facing_yaw) -> void:
	global_position = where
	velocity = Vector3.ZERO
	facing_yaw = yaw
	air_time = 0.0
	_set_state(State.AIR)
	reset_physics_interpolation()

#endregion


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	_sample_water()
	match state:
		State.GROUND:
			_process_ground(delta)
		State.AIR:
			_process_air(delta)
		State.SWIM:
			_process_swim(delta)
		State.CLIMB_OUT:
			_process_climb(delta)
	_process_stamina(delta)
	_process_facing(delta)


func _tick_timers(delta: float) -> void:
	_coyote = maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_jump_cooldown = maxf(_jump_cooldown - delta, 0.0)
	_recovery = maxf(_recovery - delta, 0.0)


func _sample_water() -> void:
	water_surface = WaterSystem.get_surface_height(global_position)
	submersion = water_surface - global_position.y if water_surface > -INF else -INF


#region Ground

func _choose_gait(amount: float) -> Gait:
	if amount < 0.05:
		return Gait.IDLE
	if want_walk or amount < profile.walk_input_threshold:
		return Gait.WALK
	if want_sprint and can_sprint():
		return Gait.SPRINT
	return Gait.RUN


func _process_ground(delta: float) -> void:
	var p := profile
	var dir := _flat(move_input)
	var amount := minf(dir.length(), 1.0)
	gait = _choose_gait(amount)
	var target_speed := 0.0
	match gait:
		Gait.WALK:
			target_speed = p.walk_speed if want_walk else p.walk_speed * clampf(amount / p.walk_input_threshold, 0.4, 1.0)
		Gait.RUN:
			target_speed = p.run_speed
		Gait.SPRINT:
			target_speed = p.sprint_speed
	if _recovery > 0.0:
		target_speed *= 0.25
	if submersion > 0.35:
		target_speed *= p.wade_speed_factor
	var target := dir.normalized() * target_speed if amount > 0.0 else Vector3.ZERO
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var accel := p.ground_decel
	if target.length_squared() > 0.0001:
		if hv.dot(target) < 0.0:
			accel = p.turn_accel
		elif target.length() > hv.length():
			accel = p.sprint_accel if gait == Gait.SPRINT and hv.length() > p.run_speed - 0.2 else p.ground_accel
	hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	# Floor snap keeps the body down; any vertical speed left over from sliding
	# over an edge would launch it off the next step.
	velocity.y = 0.0

	if _jump_buffer > 0.0 and _jump_cooldown <= 0.0 and _recovery <= 0.0:
		_do_jump()
		_move_air(delta)
		return

	_try_step_up(delta)
	move_and_slide()
	if not is_on_floor() and not _try_step_down():
		_coyote = p.coyote_time
		air_time = 0.0
		_set_state(State.AIR)
	_check_enter_swim()


## Climb low obstacles (stairs, curbs) without jumping.
func _try_step_up(delta: float) -> void:
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if hv.length() < 0.2:
		return
	var from := global_transform
	var motion := hv * delta
	if not test_move(from, motion, _test_collision):
		return
	if _test_collision.get_normal().y > 0.7:
		return  # a walkable slope; move_and_slide handles it
	var up := Vector3.UP * profile.step_height
	if test_move(from, up, _test_collision):
		up = _test_collision.get_travel()
		if up.y < 0.05:
			return
	var raised := from.translated(up)
	var ahead := hv.normalized() * maxf(motion.length(), 0.12)
	if test_move(raised, ahead, _test_collision):
		return  # still blocked: it's a wall, not a step
	var advanced := raised.translated(ahead)
	if not test_move(advanced, -up - Vector3.UP * 0.05, _test_collision):
		return
	if _test_collision.get_normal().y < cos(floor_max_angle):
		return
	var landing := advanced.origin + _test_collision.get_travel()
	var climb := landing.y - from.origin.y
	if climb <= 0.01 or climb > profile.step_height + 0.01:
		return
	# Move up AND onto the step; raising alone leaves the capsule beside the
	# edge, where floor snap pulls it straight back down.
	global_position = landing
	stepped.emit(climb)

## Keep contact when running down stairs: on a step edge the capsule's round
## bottom touches only the corner, which is too steep to count as floor, so
## the built-in floor snap lets go. Stick down if real floor lies within
## step height under the body; a ledge or steep slope still means falling.
func _try_step_down() -> bool:
	if velocity.y > 0.0:
		return false
	var reach := profile.step_height + 0.05
	var origin := global_position + Vector3.UP * 0.1
	var q := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * (reach + 0.1), collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < cos(floor_max_angle):
		return false
	if not test_move(global_transform, Vector3.DOWN * reach, _test_collision):
		return false
	var drop := _test_collision.get_travel()
	global_position += drop
	if drop.y < -0.01:
		stepped.emit(drop.y)  # negative: the visual eases the drop as well
	return true

#endregion


#region Air

func _do_jump() -> void:
	velocity.y = sqrt(2.0 * _gravity * profile.jump_height)
	_jump_buffer = 0.0
	_coyote = 0.0
	_jump_cooldown = profile.jump_cooldown
	air_time = 0.0
	_set_state(State.AIR)
	jumped.emit()


func _process_air(delta: float) -> void:
	if _coyote > 0.0 and _jump_buffer > 0.0 and _jump_cooldown <= 0.0:
		_do_jump()
	_move_air(delta)


func _move_air(delta: float) -> void:
	var p := profile
	air_time += delta
	var g := _gravity
	if velocity.y < 0.0:
		g *= p.fall_gravity_mult
	elif not jump_held:
		g *= p.jump_cut_gravity_mult
	velocity.y = maxf(velocity.y - g * delta, -p.terminal_velocity)

	var dir := _flat(move_input)
	var amount := minf(dir.length(), 1.0)
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if amount > 0.0:
		# Steer freely, but don't gain speed beyond the take-off speed (or run speed).
		var cap := maxf(hv.length(), p.run_speed * amount)
		hv = hv.move_toward(dir.normalized() * cap, p.air_accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z

	var pre_fall := -velocity.y
	move_and_slide()
	if is_on_floor() and velocity.y <= 0.0:
		_land(maxf(pre_fall, 0.0))
	_check_enter_swim()


func _land(impact: float) -> void:
	var hard := impact > profile.hard_land_speed
	if hard:
		_recovery = profile.hard_land_recovery
	_set_state(State.GROUND)
	landed.emit(impact, hard)

#endregion


#region Swimming

func _check_enter_swim() -> void:
	if state != State.SWIM and submersion > profile.swim_enter_depth:
		_set_state(State.SWIM)
		entered_water.emit()


func _process_swim(delta: float) -> void:
	var p := profile
	if water_surface == -INF:
		_set_state(State.AIR)
		exited_water.emit()
		_move_air(delta)
		return
	var dir := _flat(move_input)
	var amount := minf(dir.length(), 1.0)
	var sprinting := want_sprint and can_sprint() and amount > 0.1
	gait = Gait.SPRINT if sprinting else (Gait.RUN if amount > 0.1 else Gait.IDLE)
	var speed := (p.swim_sprint_speed if sprinting else p.swim_speed) * amount
	var target := dir.normalized() * speed if amount > 0.0 else Vector3.ZERO
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var accel := p.swim_accel if target.length() > hv.length() else p.swim_decel
	hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	# Buoyancy: damped spring toward the floating depth.
	var target_y := water_surface - p.swim_float_depth
	var err := target_y - global_position.y
	velocity.y += (err * p.buoyancy - velocity.y * p.water_drag) * delta

	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		if _try_climb_out():
			return

	move_and_slide()
	_sample_water()
	if is_on_floor() and submersion < p.swim_exit_depth:
		_set_state(State.GROUND)
		exited_water.emit()


## If swimming against a low ledge, start climbing out onto it.
func _try_climb_out() -> bool:
	var p := profile
	var fwd := get_facing_direction()
	var dir := _flat(move_input)
	if dir.length() > 0.1:
		fwd = dir.normalized()
	var space := get_world_3d().direct_space_state
	var radius := definition.capsule_radius if definition else 0.3
	var origin := Vector3(global_position.x, water_surface - 0.1, global_position.z)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * (radius + 0.7), Layers.ENVIRONMENT, [get_rid()])
	var wall := space.intersect_ray(q)
	if wall.is_empty() or (wall.normal as Vector3).y > 0.5:
		return false
	var wall_n: Vector3 = wall.normal
	var probe: Vector3 = (wall.position as Vector3) - Vector3(wall_n.x, 0.0, wall_n.z).normalized() * 0.45
	probe.y = water_surface + p.climb_out_max_height + 0.3
	q = PhysicsRayQueryParameters3D.create(probe, probe + Vector3.DOWN * (p.climb_out_max_height + 0.8), Layers.ENVIRONMENT, [get_rid()])
	var top := space.intersect_ray(q)
	if top.is_empty() or (top.normal as Vector3).y < 0.7:
		return false
	var ledge_height: float = (top.position as Vector3).y - water_surface
	if ledge_height > p.climb_out_max_height or ledge_height < -0.3:
		return false
	var dest: Vector3 = (top.position as Vector3) + Vector3.UP * 0.03
	# Is there room to stand?
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = collision_shape.shape
	sq.transform = Transform3D(Basis(), dest + collision_shape.position + Vector3.UP * 0.02)
	sq.collision_mask = Layers.ENVIRONMENT
	sq.exclude = [get_rid()]
	if not space.intersect_shape(sq, 1).is_empty():
		return false
	_climb_from = global_position
	_climb_to = dest
	_climb_t = 0.0
	facing_yaw = atan2(-wall_n.x, -wall_n.z)
	velocity = Vector3.ZERO
	_set_state(State.CLIMB_OUT)
	exited_water.emit()
	return true


func _process_climb(delta: float) -> void:
	_climb_t += delta / profile.climb_out_time
	var t := clampf(_climb_t, 0.0, 1.0)
	var up_t := smoothstep(0.0, 0.6, t)
	var fwd_t := smoothstep(0.35, 1.0, t)
	global_position = Vector3(
		lerpf(_climb_from.x, _climb_to.x, fwd_t),
		lerpf(_climb_from.y, _climb_to.y, up_t),
		lerpf(_climb_from.z, _climb_to.z, fwd_t))
	velocity = Vector3.ZERO
	if t >= 1.0:
		_set_state(State.GROUND)
		apply_floor_snap()

#endregion


func _process_stamina(delta: float) -> void:
	var p := profile
	var draining := gait == Gait.SPRINT and get_horizontal_speed() > 0.5 and (state == State.GROUND or state == State.SWIM)
	if draining:
		var drain := p.swim_sprint_drain if state == State.SWIM else p.sprint_drain
		stamina = maxf(stamina - drain * delta, 0.0)
		_regen_wait = p.stamina_regen_delay
		if stamina <= 0.0:
			exhausted = true
	else:
		_regen_wait -= delta
		if _regen_wait <= 0.0:
			stamina = minf(stamina + p.stamina_regen * delta, p.stamina_max)
	if exhausted and stamina >= p.stamina_recover_threshold:
		exhausted = false


func _process_facing(delta: float) -> void:
	if state == State.CLIMB_OUT:
		return
	var dir := _flat(move_input)
	var face := Vector3.ZERO
	if dir.length() > 0.1:
		face = dir
	elif get_horizontal_speed() > 0.6:
		face = Vector3(velocity.x, 0.0, velocity.z)
	if face == Vector3.ZERO:
		return
	var rate := profile.turn_rate * (0.35 if state == State.AIR else 1.0)
	facing_yaw = lerp_angle(facing_yaw, atan2(face.x, face.z), 1.0 - exp(-rate * delta))


func _set_state(next: State) -> void:
	if next == state:
		return
	var prev := state
	state = next
	if next != State.AIR:
		air_time = 0.0
	state_changed.emit(prev, next)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
