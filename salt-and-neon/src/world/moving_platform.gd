class_name MovingPlatform
extends AnimatableBody3D
## Moves back and forth along [member travel] with a smooth (sine) profile.
## sync_to_physics lets characters standing on it inherit its velocity.

@export var travel := Vector3(10.0, 0.0, 0.0)
@export var period := 8.0

var _origin := Vector3.ZERO
var _time := 0.0


func _ready() -> void:
	sync_to_physics = true
	_origin = position


func _physics_process(delta: float) -> void:
	_time += delta
	var t := 0.5 - 0.5 * cos(TAU * _time / period)
	position = _origin + travel * t
