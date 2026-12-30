class_name Hud
extends CanvasLayer
## What the driver sees over the road: speed and revs, score and combo, callouts, the pause
## menu and the results.

var run: Run
var root: Control
var pad: TouchPad
var veil: ColorRect
var veil_mat: ShaderMaterial
var dash: Dash
var score_l: Label
var combo_l: Label
var combo_bar: ColorRect
var combo_box: Control
var dist_l: Label
var big: Label
var small: Label
var call_box: Control
var call_t := 0.0
var call_len := 1.0
var call_scale := 1.0
var menu: Control
var gain := 0.0
var danger := 0.0
var clock := 0.0
var shown_score := 0.0
var combo_pop := 0.0
var boxed := ""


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
	score_l = Ui.label("0", 58, Ui.WHITE, Ui.heavy())
	score_l.position = Vector2(ins.x + 10, ins.y - 8)
	root.add_child(score_l)
	combo_box = Control.new()
	combo_box.position = Vector2(ins.x + 10, ins.y + 58)
	combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(combo_box)
	combo_l = Ui.label("", 40, Ui.CYAN, Ui.heavy())
	combo_l.position = Vector2(0, -4)
	combo_box.add_child(combo_l)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.13)
	track.size = Vector2(190, 5)
	track.position = Vector2(0, 48)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_box.add_child(track)
	combo_bar = ColorRect.new()
	combo_bar.color = Ui.CYAN
	combo_bar.size = Vector2(190, 5)
	combo_bar.position = Vector2(0, 48)
	combo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_box.add_child(combo_bar)
	combo_box.visible = false
	dist_l = Ui.label("", 24, Ui.GREY)
	root.add_child(dist_l)

	call_box = Control.new()
	call_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	call_box.position = Vector2(root.size.x * 0.5, 120)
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
	callout(n, "", Ui.WHITE, 0.62)
	Sfx.shot("tick", 0.5)


func callout(text: String, note: String, color: Color, size: float, seconds := 0.0) -> void:
	big.text = text
	big.add_theme_color_override("font_color", color)
	small.text = note
	call_t = 0.0
	call_len = seconds if seconds > 0.0 else (1.15 if size < 1.1 else 1.6)
	call_scale = size
	call_box.visible = true
	boxed = ""


## A callout that stays while something goes on.
func hold_callout(text: String, note: String) -> void:
	if boxed != text:
		callout(text, note, Ui.CYAN, 0.8)
		boxed = text
	small.text = note
	call_t = minf(call_t, 0.35)


func pulse(k: float) -> void:
	gain = maxf(gain, k)
	combo_pop = 1.0


func combo_lost(by_hit: bool) -> void:
	if by_hit:
		callout("COMBO LOST", "", Ui.RED, 0.8)


func nudge_focus() -> void:
	pad.jolt = 1.0


func refresh(dt: float) -> void:
	clock += dt
	gain = maxf(0.0, gain - dt * 2.6)
	danger = maxf(0.0, danger - dt * 1.3)
	combo_pop = maxf(0.0, combo_pop - dt * 4.0)
	shown_score = lerpf(shown_score, run.score, 1.0 - exp(-dt * 12.0))
	if run.score - shown_score < 1.0:
		shown_score = run.score
	score_l.text = Ui.commas(int(shown_score))
	combo_box.visible = run.combo > 0
	if run.combo > 0:
		combo_l.text = "x%.2f" % run.multiplier()
		combo_l.scale = Vector2.ONE * (1.0 + combo_pop * 0.22)
		combo_bar.size.x = 190.0 * clampf(run.combo_t / run.combo_len, 0.0, 1.0)
	dist_l.text = Ui.distance_text(run.car.odometer)
	dist_l.position = score_l.position + Vector2(2, 118 if run.combo > 0 else 66)
	if call_box.visible:
		call_t += dt
		var t := call_t / call_len
		call_box.position = Vector2(root.size.x * 0.5, 104.0 - 16.0 * smoothstep(0.7, 1.0, t))
		var pop := 1.0 + 0.35 * exp(-call_t * 16.0)
		call_box.scale = Vector2.ONE * call_scale * pop
		call_box.modulate.a = clampf(call_t * 14.0, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, t))
		if t >= 1.0:
			call_box.visible = false
			boxed = ""
	var fast := clampf((run.car.speed - 45.0) / 45.0, 0.0, 1.0)
	var on := run.cam.focus > 0.01 or fast > 0.01 or gain > 0.01 or danger > 0.01
	veil.visible = on
	if on:
		veil_mat.set_shader_parameter("focus", run.cam.focus)
		veil_mat.set_shader_parameter("speed", fast)
		veil_mat.set_shader_parameter("gain", gain)
		veil_mat.set_shader_parameter("danger", danger)
		veil_mat.set_shader_parameter("clock", fposmod(clock, 1000.0))
		veil_mat.set_shader_parameter("aspect", root.size.x / maxf(root.size.y, 1.0))
	pad.set_focus(run.focus, run.bending, dt)
	pad.modulate.a = move_toward(pad.modulate.a, 0.0 if run.car.wrecked else 1.0, dt * 3.0)
	dash.queue_redraw()


func toggle_pause() -> void:
	if run.over or run.wreck_t >= 0.0:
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
	var again := Ui.button("RESTART", func() -> void: run.again.emit(), 28)
	again.custom_minimum_size.y = 62
	v.add_child(again)
	var quit := Ui.button("BANK SCORE & EXIT", func() -> void: run.retire(), 28)
	quit.custom_minimum_size.y = 62
	v.add_child(quit)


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


func show_results(earned: int) -> void:
	pad.live = false
	pad.visible = false
	pad.release_all()
	dash.visible = false
	combo_box.visible = false
	dist_l.visible = false
	score_l.visible = false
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
	var best := int(run.score) >= Save.best_score and run.score > 0.0
	var head := Ui.label("NEW BEST" if best else "WRECKED", 34, Ui.CYAN if best else Ui.RED, Ui.heavy())
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var sc := Ui.label(Ui.commas(int(run.score)), 92, Ui.WHITE, Ui.heavy())
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var rows := [
		["DISTANCE", Ui.distance_text(run.car.odometer)], ["TOP SPEED", Ui.speed_text(run.top_speed) + " " + Ui.speed_unit()],
		["BEST COMBO", "x%.2f" % minf(1.0 + run.best_combo * 0.25, 12.0)], ["BEST SCORE", Ui.commas(Save.best_score)],
		["NEAR MISSES", str(run.near_count)], ["RAZOR CUTS", str(run.razor_count)], ["GAPS THREADED", str(run.split_count)], ["CREDITS", "+" + Ui.commas(earned)],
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
	if earned > 0:
		Sfx.shot("buy", 0.6)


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
