class_name PlayerInput
extends Node
## Turns device input into intent for the active CharacterMotor, relative to
## the camera's yaw. Character switching (Phase 7) just retargets [member motor].

@export var motor: CharacterMotor
@export var camera: ThirdPersonCamera
var enabled := true


func _ready() -> void:
	# Write intent before the motor reads it on the same physics tick.
	process_physics_priority = -10


func _physics_process(_delta: float) -> void:
	if motor == null:
		return
	if not enabled or Game.is_paused:
		motor.clear_intent()
		return
	var raw := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var yaw := camera.get_yaw() if camera else 0.0
	motor.move_input = Basis(Vector3.UP, yaw) * Vector3(raw.x, 0.0, raw.y)
	motor.want_sprint = Input.is_action_pressed(&"sprint")
	motor.want_walk = Input.is_action_pressed(&"walk")
	motor.jump_held = Input.is_action_pressed(&"jump")
	if Input.is_action_just_pressed(&"jump"):
		motor.request_jump()
