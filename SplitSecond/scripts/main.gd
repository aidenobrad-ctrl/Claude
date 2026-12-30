extends Node
## Switches between the garage and a run, behind a short fade.

var screen: Node
var fade: ColorRect
var layer: CanvasLayer
var quality: Quality
var loading: Label
var waiting := -1.0               # seconds spent getting a run ready, or -1
var busy := false                 # between screens


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	loading = Ui.label("LOADING", 34, Ui.WHITE, Ui.heavy())
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.visible = false
	fade.add_child(loading)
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
	busy = true
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if screen:
		await _fade_to(1.0, 0.22)
		screen.queue_free()
		remove_child(screen)
	get_tree().paused = false
	Engine.time_scale = 1.0
	Sfx.silence()
	screen = next
	add_child(next)
	print("split second: ", "run" if next is Run else "garage")   # ci/smoke.sh looks for these
	quality.watch(next)
	if next is Run:
		waiting = 0.0
		await Warmup.go(next)
		waiting = -1.0
		loading.visible = false
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
	await get_tree().create_timer(0.12, true, false, true).timeout
	if not busy:
		_fade_to(0.0, 0.35)


func _fade_to(alpha: float, seconds: float) -> void:
	var t := create_tween().set_ignore_time_scale(true)
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_property(fade, "color:a", alpha, seconds)
	await t.finished


## Says so if getting a run ready takes a noticeable time.
func _process(delta: float) -> void:
	if waiting >= 0.0:
		waiting += delta
		loading.visible = waiting > 0.3


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not busy and screen and screen.has_method("go_back"):
		screen.call("go_back")
