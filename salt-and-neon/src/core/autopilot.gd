class_name Autopilot
extends Node
## Drives a CharacterMotor through a list of waypoints for unattended runs
## (profiling, screenshots, soak tests). Enabled by the "--autopilot" user
## argument; otherwise it removes itself.

@export var motor: CharacterMotor
@export var player_input: PlayerInput
@export var waypoints: PackedVector3Array = []
@export var sprint := true
@export var jump_every := 3.5

var _index := 0
var _jump_clock := 0.0


func _ready() -> void:
	if not Game.args.has("autopilot") or motor == null or waypoints.is_empty():
		queue_free()
		return
	process_physics_priority = -5  # after PlayerInput, before the motor
	if player_input:
		player_input.enabled = false


func _physics_process(delta: float) -> void:
	var goal := waypoints[_index]
	var to := goal - motor.global_position
	to.y = 0.0
	if to.length() < 1.2:
		_index = (_index + 1) % waypoints.size()
		return
	motor.move_input = to.normalized()
	motor.want_sprint = sprint and motor.stamina > 30.0
	_jump_clock += delta
	motor.jump_held = _jump_clock < 0.3
	if _jump_clock > jump_every:
		_jump_clock = 0.0
		motor.request_jump()
