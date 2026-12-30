extends Node
## Switches between the garage and a run, behind a short fade.

var screen: Node
var fade: ColorRect
var layer: CanvasLayer
var quality: Quality


func _ready() -> void:
	Input.use_accumulated_input = false
	get_tree().quit_on_go_back = false
	layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0.02, 0.024, 0.031, 1)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	quality = Quality.new()
	add_child(quality)
	open_garage()


func open_garage() -> void:
	var g := Garage.new()
	g.drive.connect(open_run)
	_swap(g)


func open_run() -> void:
	var r := Run.new()
	r.leave.connect(open_garage)
	r.again.connect(open_run)
	_swap(r)


func _swap(next: Node) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween().set_ignore_time_scale(true)
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if screen:
		t.tween_property(fade, "color:a", 1.0, 0.22)
	t.tween_callback(func() -> void:
		if screen:
			screen.queue_free()
			remove_child(screen)
		get_tree().paused = false
		Engine.time_scale = 1.0
		Sfx.silence()
		screen = next
		add_child(next)
		print("split second: ", "run" if next is Run else "garage")   # ci/smoke.sh looks for these
		quality.watch(next)
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE)
	t.tween_interval(0.12)
	t.tween_property(fade, "color:a", 0.0, 0.35)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and screen and screen.has_method("go_back"):
		screen.call("go_back")
