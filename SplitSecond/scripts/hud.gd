class_name Hud
extends CanvasLayer
## What the driver sees over the road: the score with its multipliers top centre, speed and revs
## at the bottom, the pause menu and the results.

var run: Run
var root: Control
var pad: TouchPad
var veil: ColorRect
var veil_mat: ShaderMaterial
var dash: Dash
var tally: Tally
var dist_l: Label
var black: ColorRect
var big: Label
var small: Label
var call_box: Control
var call_t := 0.0
var call_len := 1.0
var call_scale := 1.0
var menu: Control
var danger := 0.0
var clock := 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.theme = Ui.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	veil = ColorRect.new()
	veil_mat = ShaderMaterial.new()
	veil_mat.shader = load("res://shaders/screen_fx.gdshader")
	veil.material = veil_mat
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veil)
	dash = Dash.new()
	dash.run = run
	root.add_child(dash)
	pad = TouchPad.new()
	pad.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(pad)
	pad.pause_tapped.connect(toggle_pause)
	pad.camera_tapped.connect(_camera)
	pad.sound_tapped.connect(func() -> void: Sfx.toggle())
	pad.focus_tapped.connect(func() -> void: run.use_focus())

	var ins := Ui.safe_insets(root)
	tally = Tally.new()
	tally.run = run
	tally.top = ins.y
	root.add_child(tally)
	dist_l = Ui.label("", 24, Ui.GREY)
	dist_l.position = Vector2(ins.x + 10, ins.y - 2)
	dist_l.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.03, 0.75))
	dist_l.add_theme_constant_override("outline_size", 6)
	root.add_child(dist_l)
	black = ColorRect.new()
	black.color = Color(0.01, 0.012, 0.018, 0.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)

	call_box = Control.new()
	call_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	call_box.position = Vector2(root.size.x * 0.5, 190)
	call_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(call_box)
	big = Ui.label("", 62, Ui.WHITE, Ui.heavy())
	small = Ui.label("", 30, Ui.WHITE, Ui.bold())
	for l: Label in [big, small]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size = Vector2(900, 80)
		l.position = Vector2(-450, 0)
		l.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.03, 0.85))
		l.add_theme_constant_override("outline_size", 10)
		call_box.add_child(l)
	small.position.y = 66
	call_box.visible = false


func _camera() -> void:
	var n := run.cam.cycle()
	Save.set_opt("camera", run.cam.mode)
	callout(n, "", Ui.WHITE, 0.5)
	Sfx.shot("tick", 0.5)


func callout(text: String, note: String, color: Color, size: float, seconds := 0.0) -> void:
	big.text = text
	big.add_theme_color_override("font_color", color)
	small.text = note
	call_t = 0.0
	call_len = seconds if seconds > 0.0 else (1.15 if size < 1.1 else 1.6)
	call_scale = size
	call_box.visible = true


func gain(points: float) -> void:
	tally.add(points)


func combo_gone() -> void:
	tally.flash = 1.0
	danger = maxf(danger, 0.35)


func saved() -> void:
	tally.saved_t = 1.3
	Sfx.shot("chime", 0.25)


## A cut to black that lifts at once, while the car is put back on the road.
func blink() -> void:
	black.color.a = 1.0
	tally.reset()
	call_box.visible = false


func nudge_focus() -> void:
	pad.jolt = 1.0


func refresh(dt: float) -> void:
	clock += dt
	danger = maxf(0.0, danger - dt * 1.3)
	black.color.a = maxf(0.0, black.color.a - dt * 2.6)
	tally.refresh(dt)
	dist_l.text = "BEST  %s\n%s" % [Ui.commas(maxi(Save.best_score, int(run.score))), Ui.distance_text(run.car.odometer)]
	if run.lost_t > 0.0:
		call_box.visible = false    # nothing may cover the RECOVER bar
	if call_box.visible:
		call_t += dt
		var t := call_t / call_len
		call_box.position = Vector2(root.size.x * 0.5, 178.0 - 16.0 * smoothstep(0.7, 1.0, t))
		call_box.scale = Vector2.ONE * call_scale
		call_box.modulate.a = clampf(call_t * 14.0, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, t))
		if t >= 1.0:
			call_box.visible = false
	var fast := clampf((run.car.speed - 45.0) / 45.0, 0.0, 1.0)
	var on := run.cam.focus > 0.01 or fast > 0.01 or danger > 0.01
	veil.visible = on
	if on:
		veil_mat.set_shader_parameter("focus", run.cam.focus)
		veil_mat.set_shader_parameter("speed", fast)
		veil_mat.set_shader_parameter("danger", danger)
		veil_mat.set_shader_parameter("clock", fposmod(clock, 1000.0))
		veil_mat.set_shader_parameter("aspect", root.size.x / maxf(root.size.y, 1.0))
	pad.set_focus(run.focus, run.bending, dt)
	dash.queue_redraw()


func toggle_pause() -> void:
	if run.over:
		return
	if menu:
		_close_menu()
		return
	get_tree().paused = true
	pad.live = false
	pad.release_all()
	Sfx.engine_on = false
	Sfx.speed = 0.0
	Sfx.slide = 0.0
	menu = _shade()
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(400, 0)
	_centre(menu, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var t := Ui.label("PAUSED", 46, Ui.WHITE, Ui.heavy())
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var resume := Ui.button("RESUME", toggle_pause, 34, true)
	resume.custom_minimum_size.y = 74
	v.add_child(resume)
	var opts := Ui.button("SETTINGS", _open_settings, 28)
	opts.custom_minimum_size.y = 62
	v.add_child(opts)
	var again := Ui.button("RESTART", func() -> void:
		run._bank(true)
		run.again.emit(), 28)
	again.custom_minimum_size.y = 62
	v.add_child(again)
	var quit := Ui.button("END RUN", func() -> void:
		_close_menu()
		run.finish(), 28)
	quit.custom_minimum_size.y = 62
	v.add_child(quit)


## The phone's back button.
func go_back() -> void:
	for c in root.get_children():
		if c is SettingsPanel and not c.is_queued_for_deletion():
			(c as SettingsPanel).go_back()
			return
	toggle_pause()


func _open_settings() -> void:
	var s := SettingsPanel.new()
	root.add_child(s)


func _close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null
	for c in root.get_children():
		if c is SettingsPanel:
			c.queue_free()
	get_tree().paused = false
	pad.live = true
	Sfx.engine_on = true


func _shade() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.01, 0.014, 0.022, 0.66)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(c)
	return c


static func _centre(parent: Control, child: Control) -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cc)
	cc.add_child(child)


func show_results() -> void:
	pad.live = false
	pad.visible = false
	pad.release_all()
	dash.visible = false
	tally.visible = false
	dist_l.visible = false
	call_box.visible = false
	Sfx.engine_on = false
	menu = _shade()
	menu.modulate.a = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(menu, "modulate:a", 1.0, 0.35)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(760, 0)
	_centre(menu, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var head := Ui.label("NEW BEST" if run.new_best else "BEST THIS SESSION", 34, Ui.CYAN if run.new_best else Ui.GREY, Ui.heavy())
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var sc := Ui.label(Ui.commas(run.best_go), 92, Ui.WHITE, Ui.heavy())
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var rows := [
		["DISTANCE", Ui.distance_text(run.car.odometer)], ["TOP SPEED", Ui.speed_text(run.top_speed) + " " + Ui.speed_unit()],
		["TOP COMBO", "x%.1f" % run.best_combo], ["BEST SCORE", Ui.commas(Save.best_score)],
		["CARS PASSED", str(run.passes)], ["CLOSE ONES", str(run.close_count)], ["SAVES", str(run.saves)], ["CREDITS", "+" + Ui.commas(run.earned)],
	]
	for r: Array in rows:
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", Ui.box(Ui.DIM, Color.TRANSPARENT, 0, 6, 14))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2(172, 0)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", -4)
		cell.add_child(cv)
		cv.add_child(Ui.label(r[0], 20, Ui.GREY))
		cv.add_child(Ui.label(r[1], 32, Ui.CYAN if r[0] == "CREDITS" else Ui.WHITE, Ui.bold()))
		grid.add_child(cell)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	v.add_child(gap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var g := Ui.button("GARAGE", func() -> void: run.leave.emit(), 30)
	g.custom_minimum_size = Vector2(240, 78)
	h.add_child(g)
	var a := Ui.button("RUN IT BACK", func() -> void: run.again.emit(), 38, true)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	if run.earned > 0:
		Sfx.shot("buy", 0.6)


## The score, top centre, the way street servers show it: points, and under them what multiplies
## the next pass. New points tick up beside it. Below, when it matters: recover, or ghost.
class Tally:
	extends Control
	var run: Run
	var top := 14.0
	var shown := 0.0
	var fresh := 0.0               # points still being added up beside the score
	var fresh_t := 9.0
	var flash := 0.0               # red, when a touch ends the combo
	var saved_t := 0.0
	var shade := Color(0.01, 0.015, 0.03, 0.75)

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func add(points: float) -> void:
		fresh = points if fresh_t > 1.1 else fresh + points
		fresh_t = 0.0

	func reset() -> void:
		shown = 0.0
		fresh_t = 9.0

	func refresh(dt: float) -> void:
		shown = lerpf(shown, run.score, 1.0 - exp(-dt * 12.0))
		if absf(run.score - shown) < 1.0:
			shown = run.score
		fresh_t += dt
		flash = maxf(0.0, flash - dt * 1.4)
		saved_t = maxf(0.0, saved_t - dt)
		queue_redraw()

	func _words(font: Font, at: Vector2, text: String, size_px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0, line := 8) -> void:
		draw_string_outline(font, at, text, align, w, size_px, line, Color(shade, shade.a * color.a))
		draw_string(font, at, text, align, w, size_px, color)

	func _chip(x: float, y: float, w: float, name_: String, value: String, color: Color, fill := -1.0, alarm := 0.0) -> void:
		draw_rect(Rect2(x, y, w, 34), Color(0.03, 0.036, 0.048, 0.62).lerp(Color(Ui.RED, 0.75), alarm))
		draw_string(Ui.semi(), Vector2(x + 10, y + 24), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Ui.GREY.lerp(Ui.WHITE, alarm))
		draw_string(Ui.bold(), Vector2(x, y + 26), value, HORIZONTAL_ALIGNMENT_RIGHT, w - 10, 27, color)
		if fill >= 0.0:
			draw_rect(Rect2(x, y + 31, w * clampf(fill, 0.0, 1.0), 3), Ui.CYAN)

	func _draw() -> void:
		if run == null or run.car == null:
			return
		var mid := size.x * 0.5
		var ghost := run.car.ghost
		var points := Ui.commas(int(shown))
		var heavy := Ui.heavy()
		_words(heavy, Vector2(mid - 300, top + 48), points, 64, Color(Ui.WHITE, 0.45 if ghost else 1.0), HORIZONTAL_ALIGNMENT_CENTER, 600, 10)
		if fresh_t < 1.5 and fresh >= 1.0:
			var half_w := heavy.get_string_size(points, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * 0.5
			_words(Ui.bold(), Vector2(mid + half_w + 16, top + 44), "+" + Ui.commas(int(fresh)), 32, Color(Ui.CYAN, 1.0 - smoothstep(1.0, 1.5, fresh_t)))
		var y := top + 62
		var chips := 3 if run.bending else 2
		var x := mid - chips * 70.0 + 3
		_chip(x, y, 134, "SPEED", "x%.1f" % run.speed_mult(), Ui.WHITE)
		_chip(x + 140, y, 134, "COMBO", "x%.1f" % run.combo, Ui.CYAN if run.combo > 1.05 else Ui.WHITE, run.combo_t / run.combo_len if run.combo > 1.0 else -1.0, flash)
		if run.bending:
			_chip(x + 280, y, 134, "SPLIT", "x2.0", Ui.CYAN)
		if run.lost_t > 0.7 and not ghost:
			_status(mid, y + 50, "RECOVER", 1.0 - run.lost_t / Run.RECOVER_T, Ui.RED)
		elif ghost:
			_status(mid, y + 50, "GHOST", maxf(run.ghost_t, 0.0) / Run.GHOST_T, Ui.CYAN)
		elif saved_t > 0.0:
			_words(Ui.bold(), Vector2(mid - 100, y + 72), "SAVED IT", 28, Color(Ui.CYAN, minf(saved_t * 3.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 200)

	func _status(mid: float, y: float, word: String, left: float, color: Color) -> void:
		_words(Ui.bold(), Vector2(mid - 120, y + 22), word, 28, color, HORIZONTAL_ALIGNMENT_CENTER, 240)
		draw_rect(Rect2(mid - 110, y + 31, 220, 6), Color(1, 1, 1, 0.16))
		draw_rect(Rect2(mid - 110, y + 31, 220.0 * clampf(left, 0.0, 1.0), 6), color)


## Speed, gear, revs and boost along the bottom.
class Dash:
	extends Control
	var run: Run

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if run == null or run.car == null:
			return
		var car := run.car
		# Sit in the middle, unless the controls leave less room than that.
		var room := run.pad.free_span()
		var fit := minf(1.0, (room.y - room.x - 24.0) / 430.0)
		var mid := clampf(size.x * 0.5, room.x + 12.0 + 165.0 * fit, maxf(room.x + 13.0 + 165.0 * fit, room.y - 12.0 - 265.0 * fit))
		draw_set_transform(Vector2(mid, size.y - 22.0), 0.0, Vector2(fit, fit))
		var c := Vector2.ZERO
		var speed := Ui.speed_text(absf(car.speed))
		var heavy := Ui.heavy()
		var semi := Ui.semi()
		var shade := Color(0.01, 0.015, 0.03, 0.75)
		draw_string_outline(heavy, c + Vector2(-130, -20), speed, HORIZONTAL_ALIGNMENT_CENTER, 260, 86, 10, shade)
		draw_string(heavy, c + Vector2(-130, -20), speed, HORIZONTAL_ALIGNMENT_CENTER, 260, 86, Ui.WHITE)
		draw_string_outline(semi, c + Vector2(78, -20), Ui.speed_unit(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, shade)
		draw_string(semi, c + Vector2(78, -20), Ui.speed_unit(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Ui.GREY)
		var gear := "R" if car.gear < 0 else str(car.gear + 1)
		draw_string_outline(heavy, c + Vector2(-132, -20), gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, 8, shade)
		draw_string(heavy, c + Vector2(-132, -20), gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Ui.CYAN if car.rpm > car.redline * 0.93 else Ui.BLUE)
		# Revs: slanted segments, the last ones red.
		var n := 30
		var full := 330.0
		var x0 := c.x - full * 0.5
		var lit := clampf(car.rpm / car.redline, 0.0, 1.0) * n
		var hot := car.rpm > car.redline * 0.95
		for i in n:
			var x := x0 + full * i / n
			var on := i < lit
			var col := Color(1, 1, 1, 0.15)
			if on:
				col = Ui.BLUE.lerp(Ui.CYAN, float(i) / n)
				if i >= n - 3 or hot:
					col = Ui.RED
			elif i >= n - 3:
				col = Color(Ui.RED, 0.30)
			var w := full / n - 3.0
			draw_colored_polygon([Vector2(x + 4, c.y - 12), Vector2(x + 4 + w, c.y - 12), Vector2(x + w, c.y), Vector2(x, c.y)], col)
		# Boost: a slim bar and its reading.
		var bx := x0 + full + 16.0
		draw_rect(Rect2(bx, c.y - 12, 84, 12), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(bx, c.y - 12, 84 * clampf(car.boost, 0.0, 1.0), 12), Ui.CYAN)
		var psi := "%d PSI" % int(round(car.psi))
		draw_string_outline(semi, Vector2(bx, c.y - 20), psi, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, shade)
		draw_string(semi, Vector2(bx, c.y - 20), psi, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Ui.GREY)
