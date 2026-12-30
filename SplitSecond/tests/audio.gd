extends Node
## Renders the live synth to memory for every engine and effect and checks level, silence when
## idle, and cost. Pass out=<dir> to keep the WAVs.
##   godot --headless --path . res://tests/audio.tscn

var bad := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("    FAIL  ", what)


func _ready() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	# Take the mixer off its thread and drive it by hand.
	Sfx.quit = true
	Sfx.thread.wait_to_finish()
	Sfx.thread = null
	Sfx._make_tables()
	for id: String in Catalog.ORDER:
		Sfx.voice = int(Catalog.CARS[id]["voice"])
		Sfx.redline = float(Catalog.CARS[id]["redline"])
		Sfx.engine_on = true
		var all := PackedVector2Array()
		Sfx._engine_tables(Sfx.voice)
		var t0 := Time.get_ticks_usec()
		var rms := _render(all, 6.0, true)
		var cost := (Time.get_ticks_usec() - t0) / 6.0e6
		print("%-24s %2d cyl  rms %.3f  peak %.3f  cost %.1f%% of one core" % [id, Sfx.voice, rms.x, rms.y, cost * 100.0])
		check(rms.x > 0.03, "too quiet")
		check(rms.y < 0.99 and rms.y > 0.1, "level is off: %.2f" % rms.y)
		if out != "":
			_save(all, out + "/" + id + ".wav")
	Sfx.silence()
	var settle := PackedVector2Array()
	_render(settle, 2.0, false)
	var none := PackedVector2Array()
	var q := _render(none, 0.5, false)
	check(q.y < 0.002, "hums when nothing is running: %.4f" % q.y)
	for s: String in Sfx.shots:
		var one := PackedVector2Array()
		Sfx.live.append({"n": s, "g": 1.0, "p": 0.0, "r": 1.0, "i": 0.0})
		var r := _render(one, 0.6, false)
		print("   %-8s peak %.2f" % [s, r.y])
		check(r.y > 0.1 and r.y < 1.6, s + " is off")
		if out != "":
			_save(one, out + "/" + s + ".wav")
		_render(settle, 1.5, false)
	print("audio: %d failed" % bad)
	get_tree().quit(1 if bad else 0)


func _render(all: PackedVector2Array, seconds: float, drive: bool) -> Vector2:
	var buf := PackedVector2Array()
	buf.resize(Sfx.BLOCK)
	var sum := 0.0
	var top := 0.0
	var n := int(seconds * Sfx.RATE / Sfx.BLOCK)
	for i in n:
		if drive:
			var t := i / float(n)
			var g := fposmod(t * 3.0, 1.0)
			Sfx.rpm = Sfx.redline * lerpf(0.45, 0.98, g)
			Sfx.engine_load = 1.0 if t < 0.85 else 0.0
			Sfx.boost = minf(1.0, g * 2.0) if t < 0.85 else 0.0
			Sfx.speed = 20.0 + 55.0 * t
			Sfx.slide = 1.0 if t > 0.6 and t < 0.7 else 0.0
			if i > 0 and g < 3.0 / n:
				Sfx.live.append({"n": "psh", "g": 0.4, "p": 0.0, "r": 1.0, "i": 0.0})
		Sfx._mix(buf)
		all.append_array(buf)
		for v in buf:
			sum += v.x * v.x
			top = maxf(top, absf(v.x))
	return Vector2(sqrt(sum / maxf(n * Sfx.BLOCK, 1.0)), top)


func _save(all: PackedVector2Array, path: String) -> void:
	var d := PackedByteArray()
	d.resize(all.size() * 4)
	for i in all.size():
		d.encode_s16(i * 4, int(clampf(all[i].x, -1.0, 1.0) * 32000.0))
		d.encode_s16(i * 4 + 2, int(clampf(all[i].y, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = int(Sfx.RATE)
	w.data = d
	w.save_to_wav(path)
