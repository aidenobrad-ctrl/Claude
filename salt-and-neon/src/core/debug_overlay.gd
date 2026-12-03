class_name DebugOverlay
extends CanvasLayer
## F3 developer overlay: frame timing, render counters and the watched
## character's movement state. Also draws a temporary stamina bar until the
## real HUD arrives in Phase 10.

@export var motor: CharacterMotor
@export var show_details := false

var _label: Label
var _stamina: ProgressBar
var _accum := 0.0


func _ready() -> void:
	layer = 50
	_label = Label.new()
	_label.position = Vector2(12, 10)
	_label.add_theme_font_size_override(&"font_size", 15)
	_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override(&"outline_size", 5)
	add_child(_label)
	_stamina = ProgressBar.new()
	_stamina.show_percentage = false
	_stamina.custom_minimum_size = Vector2(220, 10)
	_stamina.anchor_left = 0.0
	_stamina.anchor_top = 1.0
	_stamina.anchor_bottom = 1.0
	_stamina.offset_left = 24
	_stamina.offset_top = -40
	_stamina.offset_right = 244
	_stamina.offset_bottom = -30
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.15, 0.95, 0.85)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	_stamina.add_theme_stylebox_override(&"fill", fill)
	_stamina.add_theme_stylebox_override(&"background", bg)
	add_child(_stamina)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_overlay"):
		show_details = not show_details


func _process(delta: float) -> void:
	_accum += delta
	if _accum < 0.1:
		return
	_accum = 0.0
	var fps := Engine.get_frames_per_second()
	var lines := PackedStringArray()
	lines.append("%d FPS  (%.1f ms)" % [fps, 1000.0 / maxf(fps, 1.0)])
	if show_details:
		lines.append("cpu process %.2f ms | physics %.2f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		lines.append("draw calls %d | objects %d | primitives %dk" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		lines.append("vram %.0f MB" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
		if motor:
			lines.append("%s  state %s  gait %s" % [
				motor.definition.display_name if motor.definition else motor.name,
				CharacterMotor.State.keys()[motor.state], CharacterMotor.Gait.keys()[motor.gait]])
			lines.append("speed %.2f m/s  vy %.2f  pos (%.1f, %.1f, %.1f)" % [
				motor.get_horizontal_speed(), motor.velocity.y,
				motor.global_position.x, motor.global_position.y, motor.global_position.z])
			if motor.water_surface > -INF:
				lines.append("water: feet %.2f m below surface" % motor.submersion)
	else:
		lines.append("F3: details")
	_label.text = "\n".join(lines)
	if motor:
		_stamina.max_value = motor.profile.stamina_max
		_stamina.value = motor.stamina
		_stamina.modulate = Color(1, 0.35, 0.3) if motor.exhausted else Color.WHITE
		_stamina.visible = motor.stamina < motor.profile.stamina_max - 0.5
