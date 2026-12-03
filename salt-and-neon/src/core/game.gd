## Global game services (autoload "Game").
##
## Owns pause / mouse-capture state, shared physics layer constants and the
## command-line switches used by automated runs:
##   --screenshot=<path>   save a PNG of the viewport after --shot-delay frames
##   --shot-delay=<n>      frames to wait before the screenshot (default 90)
##   --profile=<path>      record frame stats for --profile-seconds, write JSON
##   --profile-seconds=<s> length of the profiling window (default 20)
##   --quit-after-shot     quit once the screenshot / profile is written
## Pass them after "--" on the Godot command line.
extends Node

signal paused_changed(is_paused: bool)

var args: Dictionary = {}
var is_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	args = _parse_user_args()
	if not DisplayServer.get_name() == "headless":
		capture_mouse(true)


func _parse_user_args() -> Dictionary:
	var out := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


func capture_mouse(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func set_paused(value: bool) -> void:
	if value == is_paused:
		return
	is_paused = value
	get_tree().paused = value
	capture_mouse(not value)
	paused_changed.emit(value)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		set_paused(not is_paused)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not is_paused:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			capture_mouse(true)
