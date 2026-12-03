extends Node3D
## Phase 1 sandbox level script: respawn when falling out of the world,
## and attach capture tools for automated screenshot/profile runs.
##
## Extra user args for screenshots (after "--"):
##   --spawn=x,y,z   --yaw=deg   --cam-yaw=deg   --cam-pitch=deg   --cam-dist=m
##   --hide-overlay  --swim (start in the pool)

@export var player: CharacterMotor
@export var camera_rig: ThirdPersonCamera
@export var kill_height := -30.0

var _spawn := Vector3.ZERO
var _spawn_yaw := 0.0


func _ready() -> void:
	_spawn = player.global_position
	_spawn_yaw = player.rotation.y
	var a := Game.args
	if a.has("spawn"):
		var p: PackedStringArray = a["spawn"].split(",")
		_spawn = Vector3(float(p[0]), float(p[1]), float(p[2]))
		player.global_position = _spawn
	if a.has("yaw"):
		player.rotation.y = deg_to_rad(float(a["yaw"]))
	if a.has("screenshot") or a.has("profile"):
		add_child(Capture.new())
	if a.has("hide-overlay"):
		var overlay := get_node_or_null(^"DebugOverlay")
		if overlay:
			overlay.visible = false
	call_deferred(&"_apply_camera_args")


func _apply_camera_args() -> void:
	var a := Game.args
	if a.has("cam-yaw"):
		camera_rig.yaw = deg_to_rad(float(a["cam-yaw"]))
		camera_rig.profile = camera_rig.profile.duplicate()
		camera_rig.profile.recenter_enabled = false
	if a.has("cam-pitch"):
		camera_rig.pitch = deg_to_rad(float(a["cam-pitch"]))
	if a.has("cam-dist"):
		camera_rig.distance = float(a["cam-dist"])
		camera_rig.set(&"_zoom_target", float(a["cam-dist"]))


func _physics_process(_delta: float) -> void:
	if player.global_position.y < kill_height:
		player.teleport(_spawn, _spawn_yaw)
		camera_rig.snap_to_target()
