## Writes the input map into project.godot. Re-run after editing the table:
##   godot --headless --path . -s res://tools/godot/setup_input_map.gd
## Gamepad layout follows the GTA-style convention: A sprint, X jump.
extends SceneTree


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


func _initialize() -> void:
	var actions := {
		"move_forward": [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_back": [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)],
		"move_left": [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)],
		"look_left": [_axis(JOY_AXIS_RIGHT_X, -1.0)],
		"look_right": [_axis(JOY_AXIS_RIGHT_X, 1.0)],
		"look_up": [_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		"look_down": [_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		"jump": [_key(KEY_SPACE), _pad(JOY_BUTTON_X)],
		"sprint": [_key(KEY_SHIFT), _pad(JOY_BUTTON_A)],
		"walk": [_key(KEY_ALT), _key(KEY_CTRL)],
		"camera_zoom_in": [_mouse(MOUSE_BUTTON_WHEEL_UP), _pad(JOY_BUTTON_DPAD_UP)],
		"camera_zoom_out": [_mouse(MOUSE_BUTTON_WHEEL_DOWN), _pad(JOY_BUTTON_DPAD_DOWN)],
		"camera_shoulder_swap": [_key(KEY_TAB), _pad(JOY_BUTTON_RIGHT_STICK)],
		"pause": [_key(KEY_ESCAPE), _pad(JOY_BUTTON_START)],
		"debug_overlay": [_key(KEY_F3)],
	}
	for action: String in actions:
		for ev: InputEvent in actions[action]:
			ev.device = -1  # InputMap.ALL_DEVICES: match any keyboard/mouse/gamepad
		var deadzone := 0.2
		if action.begins_with("look_"):
			deadzone = 0.15
		ProjectSettings.set_setting("input/" + action, {"deadzone": deadzone, "events": actions[action]})
	var err := ProjectSettings.save()
	print("input map saved: ", error_string(err))
	quit(0 if err == OK else 1)
