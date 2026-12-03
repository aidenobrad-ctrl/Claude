class_name ThirdPersonCamera
extends Node3D
## Orbit camera that follows any Node3D target (characters now, vehicles in
## Phase 2). Mouse/right-stick orbit, wheel zoom, shoulder swap, sphere-cast
## collision, auto-recenter behind a moving character, sprint FOV kick, and
## it never dips below a water surface.
##
## The rig is top-level and updated in _process from the target's
## physics-interpolated transform, so motion is smooth at any frame rate.

@export var profile: CameraProfile
@export var target: Node3D

var yaw := 0.0
var pitch := deg_to_rad(-12.0)
var distance := 3.6

var _zoom_target := 3.6
var _arm_fraction := 1.0
var _pivot := Vector3.ZERO
var _snapped := false
var _idle_look := 0.0
var _shoulder_side := 1.0
var _probe := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	if profile == null:
		profile = CameraProfile.new()
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	distance = profile.distance
	_zoom_target = distance
	_probe.radius = profile.probe_radius
	_query.shape = _probe
	_query.collision_mask = Layers.ENVIRONMENT
	camera.fov = profile.fov
	camera.current = true
	snap_to_target()


func set_target(node: Node3D, snap := true) -> void:
	target = node
	if snap:
		snap_to_target()


## Jump straight to the follow position behind the target (no smoothing).
func snap_to_target() -> void:
	_snapped = false
	if target is CharacterMotor:
		yaw = (target as CharacterMotor).facing_yaw + PI


func get_yaw() -> float:
	return yaw


func get_arm_length() -> float:
	return distance * _arm_fraction


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
		var k := deg_to_rad(profile.mouse_sensitivity)
		yaw -= rel.x * k
		pitch -= rel.y * k * (-1.0 if profile.invert_y else 1.0)
		_clamp_pitch()
		_idle_look = 0.0
	elif event.is_action_pressed(&"camera_zoom_in"):
		_zoom_target = clampf(_zoom_target - profile.zoom_step, profile.min_distance, profile.max_distance)
	elif event.is_action_pressed(&"camera_zoom_out"):
		_zoom_target = clampf(_zoom_target + profile.zoom_step, profile.min_distance, profile.max_distance)
	elif event.is_action_pressed(&"camera_shoulder_swap"):
		_shoulder_side = -_shoulder_side


func _clamp_pitch() -> void:
	pitch = clampf(pitch, deg_to_rad(profile.min_pitch), deg_to_rad(profile.max_pitch))


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var look := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if look != Vector2.ZERO and not Game.is_paused:
		var k := deg_to_rad(profile.stick_speed) * delta
		yaw -= look.x * k
		pitch -= look.y * k * (-1.0 if profile.invert_y else 1.0)
		_clamp_pitch()
		_idle_look = 0.0
	else:
		_idle_look += delta

	var motor := target as CharacterMotor
	var height := profile.pivot_height
	if motor and motor.is_swimming():
		height = profile.swim_pivot_height
	var desired := target.get_global_transform_interpolated().origin + Vector3.UP * height
	if not _snapped:
		_pivot = desired
		_arm_fraction = 1.0
		_snapped = true
	else:
		var kxz := 1.0 - exp(-profile.follow_rate_xz * delta)
		var ky := 1.0 - exp(-profile.follow_rate_y * delta)
		_pivot = Vector3(lerpf(_pivot.x, desired.x, kxz), lerpf(_pivot.y, desired.y, ky), lerpf(_pivot.z, desired.z, kxz))

	if motor:
		_auto_recenter(motor, delta)
		var sprinting := motor.gait == CharacterMotor.Gait.SPRINT and motor.get_horizontal_speed() > motor.profile.run_speed
		var fov_target := profile.fov + (profile.sprint_fov_add if sprinting else 0.0)
		camera.fov = lerpf(camera.fov, fov_target, 1.0 - exp(-profile.fov_rate * delta))

	distance = lerpf(distance, _zoom_target, 1.0 - exp(-profile.zoom_rate * delta))
	var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var offset := basis * Vector3(profile.shoulder_offset * _shoulder_side, 0.0, distance)

	# Sphere-cast from the pivot to the desired camera spot.
	_query.transform = Transform3D(Basis(), _pivot)
	_query.motion = offset
	if target is CollisionObject3D:
		_query.exclude = [(target as CollisionObject3D).get_rid()]
	var res := get_world_3d().direct_space_state.cast_motion(_query)
	var free_fraction := res[0] if res.size() > 0 else 1.0
	if free_fraction < _arm_fraction:
		_arm_fraction = free_fraction  # pull in immediately
	else:
		_arm_fraction = lerpf(_arm_fraction, free_fraction, 1.0 - exp(-profile.collision_recover_rate * delta))
	var cam_pos := _pivot + offset * _arm_fraction

	var water := WaterSystem.get_surface_height(cam_pos)
	if water > -INF and cam_pos.y < water + profile.min_water_clearance:
		cam_pos.y = water + profile.min_water_clearance

	global_transform = Transform3D(basis, cam_pos)


func _auto_recenter(motor: CharacterMotor, delta: float) -> void:
	if not profile.recenter_enabled or _idle_look < profile.recenter_delay:
		return
	var speed := motor.get_horizontal_speed()
	if speed < profile.recenter_min_speed:
		return
	var rate := deg_to_rad(profile.recenter_speed) * clampf(speed / motor.profile.run_speed, 0.0, 1.5)
	yaw = rotate_toward(yaw, motor.facing_yaw + PI, rate * delta)
	pitch = rotate_toward(pitch, deg_to_rad(-12.0), rate * 0.5 * delta)
