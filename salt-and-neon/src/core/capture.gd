class_name Capture
extends Node
## Screenshot and frame-profile capture for automated runs. Created by a
## level when Game.args contains --screenshot or --profile.
##
## The profile JSON holds frame time stats (avg / p50 / p95 / p99 / max), CPU
## process & physics time, and render counters, so each phase can be compared.
##
## "wall_ms" is real time between frames, measured here; with --fixed-fps in
## a headless run (no rendering) it is the CPU cost of one game frame.
## Godot's TIME_PROCESS / TIME_PHYSICS_PROCESS monitors are the worst frame
## of each real second, so they are only meaningful when frames are slower
## than real time or close to it.

var _frames := 0
var _shot_path := ""
var _shot_delay := 90
var _profile_path := ""
var _profile_seconds := 20.0
var _warmup := 2.0
var _elapsed := 0.0
var _samples: Array[Dictionary] = []
var _done_shot := false
var _done_profile := false
var _last_usec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shot_path = Game.args.get("screenshot", "")
	_shot_delay = int(Game.args.get("shot-delay", "90"))
	_profile_path = Game.args.get("profile", "")
	_profile_seconds = float(Game.args.get("profile-seconds", "20"))
	_done_shot = _shot_path == ""
	_done_profile = _profile_path == ""


func _process(delta: float) -> void:
	_frames += 1
	_elapsed += delta
	var now := Time.get_ticks_usec()
	var wall_ms := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	if not _done_shot and _frames >= _shot_delay:
		_take_screenshot()
	if not _done_profile and _elapsed > _warmup:
		_samples.append({
			"dt": delta,
			"wall": wall_ms,
			"process": Performance.get_monitor(Performance.TIME_PROCESS),
			"physics": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		})
		if _elapsed > _warmup + _profile_seconds:
			_write_profile()
	if _done_shot and _done_profile and Game.args.has("quit-after-shot"):
		get_tree().quit()


func _take_screenshot() -> void:
	_done_shot = true
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shot_path.get_base_dir())
	img.save_png(_shot_path)
	print("[capture] screenshot -> ", _shot_path)


static func _percentile(sorted: Array, q: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(int(round(q * (sorted.size() - 1))), 0, sorted.size() - 1)]


func _stats(key: String, scale := 1.0) -> Dictionary:
	var v: Array = []
	for s in _samples:
		v.append(float(s[key]) * scale)
	v.sort()
	var total := 0.0
	for x in v:
		total += x
	return {
		"avg": total / maxf(v.size(), 1),
		"p50": _percentile(v, 0.5),
		"p95": _percentile(v, 0.95),
		"p99": _percentile(v, 0.99),
		"max": v.back() if not v.is_empty() else 0.0,
	}


func _write_profile() -> void:
	_done_profile = true
	var report := {
		"godot": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_driver_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"resolution": get_viewport().get_visible_rect().size,
		"frames": _samples.size(),
		"seconds": _profile_seconds,
		"frame_ms": _stats("dt", 1000.0),
		"wall_ms": _stats("wall"),
		"headless": DisplayServer.get_name() == "headless",
		"cpu_process_ms": _stats("process", 1000.0),
		"cpu_physics_ms": _stats("physics", 1000.0),
		"draw_calls": _stats("draw_calls"),
		"objects": _stats("objects"),
		"primitives": _stats("primitives"),
		"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	}
	DirAccess.make_dir_recursive_absolute(_profile_path.get_base_dir())
	var f := FileAccess.open(_profile_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("[capture] profile -> ", _profile_path)
