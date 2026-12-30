extends Node
## All of the game's sound, synthesised live into an AudioStreamGenerator on its own thread.
## Autoloaded as Sfx. The run feeds it physics (revs, load, boost, speed, slide); one-shots
## (blow-off, close-pass whoosh, crash, clicks) are mixed on top. Nothing here is a recording.
##
## Muting stops the player altogether. The game never asks Android for audio focus, so the
## music the player already has running keeps going either way.

const RATE := 22050.0
const BLOCK := 256
const TABLE := 2048
const NOISE := 32768

# Set by the game every frame; read by the synth thread.
var engine_on := false
var rpm := 900.0
var redline := 7000.0
var engine_load := 0.0
var boost := 0.0
var speed := 0.0
var slide := 0.0
var scrape := 0.0
var pace := 1.0                   # time scale, bends every pitch
var voice := 4

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var thread: Thread
var lock := Mutex.new()
var quit := false
var muted := false
var queue: Array[Dictionary] = []

# Synth state (thread only).
var wave_soft := {}
var wave_hard := {}
var pulse := {}
var sine := PackedFloat32Array()
var white := PackedFloat32Array()
var wind := PackedFloat32Array()
var tyre := PackedFloat32Array()
var shots := {}
var live: Array[Dictionary] = []
var ph_engine := 0.0
var ph_turbo := 0.0
var ph_wind := 0.0
var ph_tyre := 0.0
var ph_noise := 0
var s_inc := 0.0
var s_load := 0.0
var s_amp := 0.0
var s_turbo := 0.0
var s_wind := 0.0
var s_tyre := 0.0
var s_pace := 1.0
var lp_l := 0.0
var peak := 0.0                   # last block's level, for the tests
var blocks := 0
var busy_us := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.12
	player = AudioStreamPlayer.new()
	player.stream = g
	player.volume_db = -3.0
	add_child(player)
	thread = Thread.new()
	thread.start(_run)
	set_muted(not bool(Save.opt("sfx")))


func _exit_tree() -> void:
	quit = true
	if thread and thread.is_started():
		thread.wait_to_finish()


func set_muted(m: bool) -> void:
	muted = m
	lock.lock()
	queue.clear()
	playback = null
	lock.unlock()
	if m:
		player.stop()
	else:
		player.play()
		lock.lock()
		playback = player.get_stream_playback()
		lock.unlock()


func toggle() -> bool:
	var on := not bool(Save.opt("sfx"))
	Save.set_opt("sfx", on)
	set_muted(not on)
	return on


## Queues a one-shot: psh, whoosh, crash, thud, tick, pop, focus, chime, buy.
func shot(shot_name: String, gain := 1.0, pan := 0.0, pitch := 1.0) -> void:
	if muted:
		return
	lock.lock()
	if queue.size() < 12:
		queue.append({"n": shot_name, "g": gain, "p": clampf(pan, -1.0, 1.0), "r": pitch, "i": 0.0})
	lock.unlock()


func silence() -> void:
	engine_on = false
	boost = 0.0
	speed = 0.0
	slide = 0.0
	scrape = 0.0
	pace = 1.0


# ---- Synth thread ------------------------------------------------------------------------------
func _run() -> void:
	_make_tables()
	var buf := PackedVector2Array()
	buf.resize(BLOCK)
	while not quit:
		lock.lock()
		var pb := playback
		var ready := pb != null and pb.get_frames_available() >= BLOCK
		if ready:
			for q in queue:
				if live.size() < 8:
					live.append(q)
			queue.clear()
		lock.unlock()
		if not ready:
			OS.delay_msec(4)
			continue
		var t0 := Time.get_ticks_usec()
		_mix(buf)
		busy_us += Time.get_ticks_usec() - t0
		blocks += 1
		lock.lock()
		if playback == pb:
			pb.push_buffer(buf)
		lock.unlock()


func _make_tables() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	sine.resize(TABLE)
	for i in TABLE:
		sine[i] = sin(TAU * i / TABLE)
	white.resize(NOISE)
	wind.resize(NOISE)
	tyre.resize(NOISE)
	var a := 0.0
	var b := 0.0
	var bp1 := 0.0
	var bp2 := 0.0
	for i in NOISE:
		var w := r.randf_range(-1.0, 1.0)
		white[i] = w
		a += (w - a) * 0.09
		b += (a - b) * 0.25
		wind[i] = (a * 0.75 + b) * 2.6
		# Rubber: noise ringing through a resonator near 1 kHz.
		var f := 2.0 * sin(PI * 1040.0 / RATE)
		bp1 += f * bp2
		var hp := w * 0.5 - bp1 - 0.09 * bp2
		bp2 += f * hp
		tyre[i] = clampf(bp2 * 0.42, -1.0, 1.0)
	# Cross-fade the loop ends.
	for t: PackedFloat32Array in [wind, tyre]:
		for i in 1024:
			var k := i / 1024.0
			t[i] = t[i] * k + t[NOISE - 1024 + i] * (1.0 - k)
	shots["psh"] = _burst(0.42, func(t: float, n: float) -> float:
		var flutter := 0.72 + 0.28 * sin(TAU * 27.0 * t)
		return n * exp(-t * 8.5) * flutter * minf(1.0, t * 220.0), 0.55, r)
	shots["pop"] = _burst(0.16, func(t: float, n: float) -> float:
		return (n * 0.8 + sin(TAU * 92.0 * t)) * exp(-t * 34.0), 0.30, r)
	shots["whoosh"] = _burst(0.50, func(t: float, n: float) -> float:
		var e := exp(-pow((t - 0.17) / 0.085, 2.0))
		return (n * 1.5 + 0.5 * sin(TAU * (210.0 - 170.0 * t) * t)) * e, 0.16, r)
	shots["thud"] = _burst(0.30, func(t: float, n: float) -> float:
		return (n * 0.9 * exp(-t * 26.0) + sin(TAU * (88.0 - 90.0 * t) * t) * exp(-t * 13.0)), 0.35, r)
	shots["crash"] = _burst(1.5, func(t: float, n: float) -> float:
		var glass := sin(TAU * 2310.0 * t) * sin(TAU * 3170.0 * t) * exp(-t * 6.0) * 0.30
		var boom := sin(TAU * (74.0 - 26.0 * t) * t) * exp(-t * 5.5)
		var crunch := n * (exp(-t * 7.0) + 0.55 * exp(-pow((t - 0.21) / 0.05, 2.0)) + 0.35 * exp(-pow((t - 0.42) / 0.07, 2.0)))
		return boom * 1.1 + crunch + glass, 0.42, r)
	shots["tick"] = _burst(0.05, func(t: float, n: float) -> float:
		return (sin(TAU * 1450.0 * t) * 0.6 + n * 0.25) * exp(-t * 95.0), 0.8, r)
	shots["chime"] = _burst(0.42, func(t: float, _n: float) -> float:
		return (sin(TAU * 660.0 * t) + 0.5 * sin(TAU * 1320.0 * t) + 0.22 * sin(TAU * 1980.0 * t)) * exp(-t * 9.0) * 0.5, 1.0, r)
	shots["buy"] = _burst(0.55, func(t: float, _n: float) -> float:
		var f := 520.0 if t < 0.09 else 780.0
		return (sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t)) * exp(-maxf(t - 0.09, 0.0) * 8.0) * 0.5, 1.0, r)
	shots["focus"] = _burst(0.95, func(t: float, n: float) -> float:
		var f := 46.0 + 150.0 * exp(-t * 5.0)
		return (sin(TAU * f * t) * 0.9 + n * 0.22 * exp(-t * 3.0)) * exp(-t * 2.4) * minf(1.0, t * 40.0), 0.12, r)


func _burst(length: float, f: Callable, lowpass: float, r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		y += (r.randf_range(-1.0, 1.0) - y) * lowpass
		var v: float = f.call(i / RATE, y)
		out[i] = clampf(v * minf(1.0, (n - i) / 300.0), -1.4, 1.4)
	return out


## One engine cycle (two turns of the crank) for a cylinder count: a mellow table for
## cruising and a hard-edged one for full load, plus the firing pulse that shapes the hiss.
func _engine_tables(cyl: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 40 + cyl
	var soft := PackedFloat32Array()
	var hard := PackedFloat32Array()
	var env := PackedFloat32Array()
	soft.resize(TABLE)
	hard.resize(TABLE)
	env.resize(TABLE)
	var top := 120
	for h in range(1, top):
		var m := float(h) / cyl
		var on_beat := h % cyl == 0
		var half := h % maxi(cyl / 2, 1) == 0
		var amp := 0.0
		if on_beat:
			amp = 1.0
		elif half:
			amp = 0.42 if cyl == 8 else 0.20     # a cross-plane V8 burbles
		else:
			amp = 0.07 if cyl != 8 else 0.12
		amp *= r.randf_range(0.75, 1.25)
		var a_soft := amp / pow(m + 0.35, 1.75)
		# A formant around the exhaust's resonance gives the hard tone its bark.
		var a_hard := amp / pow(m + 0.35, 0.95) * (1.0 + 0.9 * exp(-pow((m - 2.6) / 1.1, 2.0)))
		if h > 84:
			a_hard *= (top - h) / 36.0
		var ph := r.randf() * TABLE if not on_beat else 0.0
		for i in TABLE:
			var s := sine[int(i * h + ph) & (TABLE - 1)]
			soft[i] += s * a_soft
			hard[i] += s * a_hard
	var ps := 0.001
	var pw := 0.001
	for i in TABLE:
		ps = maxf(ps, absf(soft[i]))
		pw = maxf(pw, absf(hard[i]))
		var t := fposmod(float(i) * cyl / TABLE, 1.0)
		env[i] = exp(-t * 4.5)
	for i in TABLE:
		soft[i] /= ps
		hard[i] /= pw
	wave_soft[cyl] = soft
	wave_hard[cyl] = hard
	pulse[cyl] = env


func _mix(buf: PackedVector2Array) -> void:
	var cyl := voice
	if not wave_soft.has(cyl):
		_engine_tables(cyl)
	var soft: PackedFloat32Array = wave_soft[cyl]
	var hard: PackedFloat32Array = wave_hard[cyl]
	var env: PackedFloat32Array = pulse[cyl]
	var k := 1.0 / BLOCK
	s_pace = lerpf(s_pace, clampf(pace, 0.35, 1.0), 0.10)
	var bend := lerpf(0.42, 1.0, s_pace)
	var rev := clampf(rpm / redline, 0.0, 1.1)

	# Targets for the end of this block; everything ramps there to avoid zipper noise.
	var inc_to := rpm / 120.0 / RATE * TABLE * bend
	var load_to := clampf(engine_load, 0.0, 1.0)
	var amp_to := (0.15 + 0.17 * rev + 0.13 * load_to) if engine_on else 0.0
	var turbo_to := boost * boost * 0.055 if engine_on else 0.0
	var wind_to := clampf(pow(maxf(speed - 8.0, 0.0) / 85.0, 1.6), 0.0, 1.2) * 0.42
	var tyre_to := clampf(slide, 0.0, 1.0) * 0.30 + clampf(scrape, 0.0, 1.0) * 0.22
	if s_inc <= 0.0:
		s_inc = inc_to
	var d_inc := (inc_to - s_inc) * k * 0.5
	var d_load := (load_to - s_load) * k * 0.35
	var d_amp := (amp_to - s_amp) * k * 0.3
	var d_turbo := (turbo_to - s_turbo) * k * 0.3
	var d_wind := (wind_to - s_wind) * k * 0.2
	var d_tyre := (tyre_to - s_tyre) * k * 0.4
	var turbo_inc := (2100.0 + 5200.0 * boost + 900.0 * rev) / RATE * TABLE * bend
	var wind_inc := (0.55 + clampf(speed / 90.0, 0.0, 1.0) * 0.75) * bend
	var tyre_inc := (0.80 + clampf(speed / 80.0, 0.0, 1.0) * 0.35) * bend
	var tone := lerpf(0.10, 0.62, s_pace) * (0.45 + 0.55 * s_load) + 0.12
	var tm := TABLE - 1
	var nm := NOISE - 1
	var quiet := amp_to + s_amp + wind_to + s_wind + tyre_to + s_tyre < 0.0005
	if quiet:
		buf.fill(Vector2.ZERO)
	else:
		for i in BLOCK:
			s_inc += d_inc
			s_load += d_load
			s_amp += d_amp
			ph_engine += s_inc
			var e := int(ph_engine) & tm
			ph_noise = (ph_noise + 1) & nm
			var n := white[ph_noise]
			var x := soft[e] * (1.0 - s_load) + hard[e] * s_load + n * env[e] * (0.10 + 0.22 * s_load)
			lp_l += (x - lp_l) * tone
			var y := lp_l * s_amp * 2.2
			if s_turbo > 0.0005 or d_turbo > 0.0:
				s_turbo += d_turbo
				ph_turbo += turbo_inc
				y += sine[int(ph_turbo) & tm] * s_turbo
			if s_tyre > 0.0008 or d_tyre > 0.0:
				s_tyre += d_tyre
				ph_tyre += tyre_inc
				y += tyre[int(ph_tyre) & nm] * s_tyre
			s_wind += d_wind
			ph_wind += wind_inc
			var wi := int(ph_wind)
			var wl := wind[wi & nm] * s_wind
			var wr := wind[(wi + 9871) & nm] * s_wind
			buf[i] = Vector2(y + wl, y + wr)
		ph_engine = fposmod(ph_engine, TABLE)
		ph_turbo = fposmod(ph_turbo, TABLE)
		ph_wind = fposmod(ph_wind, NOISE)
		ph_tyre = fposmod(ph_tyre, NOISE)
	for j in range(live.size() - 1, -1, -1):
		var q := live[j]
		var data: PackedFloat32Array = shots.get(q["n"], PackedFloat32Array())
		var at: float = q["i"]
		var step: float = q["r"] * lerpf(0.75, 1.0, s_pace)
		var g: float = q["g"]
		var p: float = q["p"]
		var gl := g * minf(1.0, 1.0 - p)
		var gr := g * minf(1.0, 1.0 + p)
		var size := data.size()
		for i in BLOCK:
			var a := int(at)
			if a >= size:
				break
			var d := data[a]
			buf[i] += Vector2(d * gl, d * gr)
			at += step
		q["i"] = at
		if int(at) >= size:
			live.remove_at(j)
	# Soft limiter.
	var top := 0.0
	for i in BLOCK:
		var f := buf[i]
		f = Vector2(f.x / (1.0 + absf(f.x) * 0.45), f.y / (1.0 + absf(f.y) * 0.45))
		buf[i] = f
		top = maxf(top, absf(f.x))
	peak = top
