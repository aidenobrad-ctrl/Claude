class_name Quality
extends Node
## Picks render settings. On Auto it watches the frame rate and trades 3D resolution (the UI
## always stays sharp) for speed, in small steps, and switches bloom off as a last resort.

const LEVELS := {
	1: {"lines": 620.0, "msaa": Viewport.MSAA_DISABLED, "glow": false},
	2: {"lines": 800.0, "msaa": Viewport.MSAA_2X, "glow": true},
	3: {"lines": 1080.0, "msaa": Viewport.MSAA_4X, "glow": true},
}
const SCALES: Array[float] = [0.42, 0.5, 0.58, 0.66, 0.75, 0.86, 1.0]

var env: Environment
var auto := true
var step := 4
var glow := true
var acc_t := 0.0
var acc_n := 0
var calm := 0
var was_long := false
var lines := 720.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Save.changed.connect(apply)
	apply()


func watch(screen: Node) -> void:
	env = null
	for c in screen.get_children():
		if c is WorldEnvironment:
			env = (c as WorldEnvironment).environment
	apply()


func apply() -> void:
	var vp := get_viewport()
	lines = maxf(float(DisplayServer.window_get_size().y), 1.0)
	var q := int(Save.opt("quality"))
	auto = q == 0
	if auto:
		vp.msaa_3d = Viewport.MSAA_2X
		# Start where a mid-range phone is comfortable: about 760 lines.
		if acc_n == 0 and calm == 0:
			step = _nearest(760.0 / lines)
		vp.scaling_3d_scale = SCALES[step]
	else:
		var l: Dictionary = LEVELS[q]
		vp.msaa_3d = l["msaa"]
		vp.scaling_3d_scale = clampf(float(l["lines"]) / lines, 0.35, 1.0)
		glow = l["glow"]
	if env:
		env.glow_enabled = glow


func _nearest(x: float) -> int:
	var best := 0
	for i in SCALES.size():
		if absf(SCALES[i] - x) < absf(SCALES[best] - x):
			best = i
	return best


func _process(delta: float) -> void:
	if not auto or get_tree().paused or OS.has_feature("headless"):
		return
	# One long frame on its own is loading. Several in a row mean the phone is struggling.
	var long := delta > 0.5
	var alone := long and not was_long
	was_long = long
	if alone:
		return
	acc_t += delta / maxf(Engine.time_scale, 0.02)
	acc_n += 1
	if acc_t < 2.0:
		return
	var fps := acc_n / acc_t
	acc_t = 0.0
	acc_n = 0
	if fps < 53.0:
		calm = 0
		if step > 0:
			step -= 2 if fps < 40.0 and step > 1 else 1
			get_viewport().scaling_3d_scale = SCALES[step]
		elif glow and env:
			glow = false
			env.glow_enabled = false
	elif fps > 58.0:
		calm += 1
		# Only climb after a long smooth stretch, so it settles instead of hunting.
		if calm >= 8 and step < SCALES.size() - 1 and SCALES[step + 1] * lines <= 1100.0:
			calm = 0
			step += 1
			get_viewport().scaling_3d_scale = SCALES[step]
