class_name TouchPad
extends Control
## The driving controls. Reads raw touches, so steering, pedals, handbrake and focus all work
## at once with any number of fingers.

signal pause_tapped
signal camera_tapped
signal sound_tapped
signal focus_tapped

enum { BUTTONS, SLIDER, TILT }

var mode := BUTTONS
var auto_gas := true
var fingers := {}                 # finger index -> control name
var points := {}                  # finger index -> position
var slide_from := 0.0
var slide_x := 0.0
var steer := 0.0
var tilt := 0.0
var rects := {}
var live := true
var focus := 0.0
var bending := false
var focus_ready := false
var jolt := 0.0
var sound_on := true
var insets := Vector4(20, 14, 20, 14)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)
	Save.changed.connect(layout)
	layout()


func layout() -> void:
	mode = int(Save.opt("steer_mode"))
	auto_gas = bool(Save.opt("auto_gas"))
	sound_on = bool(Save.opt("sfx"))
	insets = Ui.safe_insets(self)
	var w := size.x
	var h := size.y
	var l := insets.x + 8.0
	var r := w - insets.z - 8.0
	var b := h - insets.w - 8.0
	rects.clear()
	if mode == BUTTONS:
		rects["left"] = Rect2(l, b - 168, 168, 168)
		rects["right"] = Rect2(l + 182, b - 168, 168, 168)
	elif mode == SLIDER:
		rects["slider"] = Rect2(l, b - 150, 372, 150)
	if auto_gas:
		rects["brake"] = Rect2(r - 176, b - 190, 176, 190)
		rects["hand"] = Rect2(r - 312, b - 120, 122, 120)
	else:
		rects["gas"] = Rect2(r - 142, b - 236, 142, 236)
		rects["brake"] = Rect2(r - 292, b - 176, 138, 176)
		rects["hand"] = Rect2(r - 420, b - 116, 116, 116)
	rects["focus"] = Rect2(r - 150, b - (358 if auto_gas else 400), 150, 150)
	var t := insets.y + 4.0
	rects["pause"] = Rect2(r - 66, t, 66, 66)
	rects["camera"] = Rect2(r - 142, t, 66, 66)
	rects["sound"] = Rect2(r - 218, t, 66, 66)
	queue_redraw()


## The stretch of the bottom edge between the steering and the pedals.
func free_span() -> Vector2:
	var from := insets.x
	var to: float = (rects["hand"] as Rect2).position.x
	for k: String in ["right", "slider"]:
		if rects.has(k):
			from = maxf(from, (rects[k] as Rect2).end.x)
	if mode == TILT:
		from = insets.x + 250.0
	return Vector2(from, to)


func release_all() -> void:
	fingers.clear()
	points.clear()
	slide_x = 0.0
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		release_all()


func _hit(p: Vector2) -> String:
	# Steering owns the whole lower left: thumbs wander.
	var zone := ""
	var best := 34.0
	for k: String in rects:
		var r: Rect2 = rects[k]
		var d := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()
		if d < best:
			best = d
			zone = k
	if zone == "" and mode != TILT and p.x < size.x * 0.40 and p.y > size.y * 0.42:
		return "slider" if mode == SLIDER else ("left" if p.x < _mid() else "right")
	return zone


func _mid() -> float:
	return (rects["left"] as Rect2).end.x + 7.0 if rects.has("left") else 0.0


func _input(event: InputEvent) -> void:
	if not live or not is_visible_in_tree() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var e := make_input_local(event) as InputEventScreenTouch
		if e.pressed:
			_press(e.index, e.position)
		elif fingers.has(e.index):
			fingers.erase(e.index)
			points.erase(e.index)
			slide_x = 0.0
			queue_redraw()
	elif event is InputEventScreenDrag:
		var e := make_input_local(event) as InputEventScreenDrag
		_move(e.index, e.position)
	elif event is InputEventMouseButton and not OS.has_feature("mobile"):
		var e := make_input_local(event) as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(99, e.position)
			else:
				fingers.erase(99)
				slide_x = 0.0
				queue_redraw()
	elif event is InputEventMouseMotion and fingers.has(99):
		_move(99, (make_input_local(event) as InputEventMouseMotion).position)


func _press(index: int, p: Vector2) -> void:
	var k := _hit(p)
	if k == "":
		return
	match k:
		"pause":
			pause_tapped.emit()
			return
		"camera":
			camera_tapped.emit()
			return
		"sound":
			sound_tapped.emit()
			sound_on = bool(Save.opt("sfx"))
			queue_redraw()
			return
		"focus":
			focus_tapped.emit()
	fingers[index] = k
	points[index] = p
	if k == "slider":
		slide_from = p.x
		slide_x = 0.0
	queue_redraw()


func _move(index: int, p: Vector2) -> void:
	if not fingers.has(index):
		return
	points[index] = p
	var k: String = fingers[index]
	if k == "left" or k == "right":
		# Slide the thumb across to change direction without lifting it.
		var mid := _mid()
		var now := k
		if p.x < mid - 6.0:
			now = "left"
		elif p.x > mid + 6.0:
			now = "right"
		if now != k:
			fingers[index] = now
			queue_redraw()
	elif k == "slider":
		slide_x = p.x - slide_from
		# Past full lock the origin follows the thumb, so reversing always bites at once.
		var reach := 105.0
		if absf(slide_x) > reach:
			slide_from = p.x - signf(slide_x) * reach
			slide_x = signf(slide_x) * reach
		queue_redraw()
	elif k == "gas" or k == "brake":
		var other := "brake" if k == "gas" else "gas"
		if rects.has(other) and (rects[other] as Rect2).has_point(p):
			fingers[index] = other
			queue_redraw()


func held(k: String) -> bool:
	return fingers.values().has(k)


## Hands the driver's inputs to the car.
func read(car: PlayerCar) -> void:
	var s := 0.0
	match mode:
		BUTTONS:
			s = float(held("right")) - float(held("left"))
		SLIDER:
			var x := slide_x / 105.0
			s = signf(x) * maxf(absf(x) - 0.05, 0.0) / 0.95 if held("slider") else 0.0
		TILT:
			var g := Input.get_gravity()
			if g.length() < 1.0:
				g = Input.get_accelerometer()
			var angle := rad_to_deg(atan2(g.x, Vector2(g.y, g.z).length())) if g.length() > 1.0 else 0.0
			angle = signf(angle) * maxf(absf(angle) - 1.2, 0.0)
			tilt = lerpf(tilt, clampf(angle / 24.0, -1.0, 1.0), 0.16)
			s = tilt
	var gas := 1.0 if held("gas") else 0.0
	var brake := 1.0 if held("brake") else 0.0
	var hand := held("hand")
	if not OS.has_feature("mobile"):
		s += float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
			gas = 1.0
		if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
			brake = 1.0
		hand = hand or Input.is_key_pressed(KEY_SPACE)
	if auto_gas and brake < 0.1:
		gas = 1.0
	steer = clampf(s, -1.0, 1.0)
	car.in_steer = steer
	car.in_gas = 0.0 if brake > 0.1 else gas
	car.in_brake = brake
	car.in_hand = hand


func _unhandled_key_input(event: InputEvent) -> void:
	if not live or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_C: camera_tapped.emit()
		KEY_M: sound_tapped.emit()
		KEY_SHIFT: focus_tapped.emit()
		KEY_ESCAPE, KEY_P: pause_tapped.emit()


# ---- Drawing -------------------------------------------------------------------------------------
func _plate(r: Rect2, on: bool, tint := Ui.BLUE) -> void:
	var sb := Ui.box(Color(tint, 0.40) if on else Color(0.03, 0.04, 0.055, 0.42), Color(tint, 0.95) if on else Color(1, 1, 1, 0.20), 2, 16, 0)
	draw_style_box(sb, r)


func _draw() -> void:
	var white := Color(1, 1, 1, 0.92)
	if rects.has("left"):
		for k: String in ["left", "right"]:
			var r: Rect2 = rects[k]
			_plate(r, held(k))
			var c := r.get_center()
			var d := -1.0 if k == "left" else 1.0
			draw_polyline([c + Vector2(-17 * d, -34), c + Vector2(19 * d, 0), c + Vector2(-17 * d, 34)], white, 9.0, true)
	if rects.has("slider"):
		var r: Rect2 = rects["slider"]
		_plate(r, false)
		var c := r.get_center()
		var on := held("slider")
		draw_line(Vector2(r.position.x + 40, c.y), Vector2(r.end.x - 40, c.y), Color(1, 1, 1, 0.22), 6.0, true)
		draw_line(c + Vector2(0, -16), c + Vector2(0, 16), Color(1, 1, 1, 0.35), 3.0)
		var x := c.x + slide_x / 105.0 * (r.size.x * 0.5 - 60.0)
		draw_line(c, Vector2(x, c.y), Ui.BLUE, 8.0, true)
		draw_circle(Vector2(x, c.y), 38.0, Ui.BLUE if on else Color(1, 1, 1, 0.75), true, -1.0, true)
		draw_circle(Vector2(x, c.y), 30.0, Color(0.03, 0.04, 0.055, 0.85), true, -1.0, true)
	if mode == TILT:
		var c := Vector2(insets.x + 128.0, size.y - insets.w - 44.0)
		draw_line(c + Vector2(-110, 0), c + Vector2(110, 0), Color(1, 1, 1, 0.22), 6.0, true)
		draw_line(c + Vector2(0, -14), c + Vector2(0, 14), Color(1, 1, 1, 0.35), 3.0)
		draw_circle(c + Vector2(steer * 105.0, 0), 13.0, Ui.CYAN, true, -1.0, true)
	if rects.has("gas"):
		_pedal(rects["gas"], held("gas"), "GAS", Ui.BLUE)
	_pedal(rects["brake"], held("brake"), "BRAKE", Ui.RED)
	var h: Rect2 = rects["hand"]
	_plate(h, held("hand"), Ui.CYAN)
	var hc := h.get_center()
	draw_arc(hc + Vector2(0, -8), 24.0, 0, TAU, 40, white, 5.0, true)
	draw_string(Ui.bold(), hc + Vector2(-20, 3), "P", HORIZONTAL_ALIGNMENT_CENTER, 40, 32, white)
	draw_string(Ui.semi(), Vector2(h.position.x, h.end.y - 12), "DRIFT", HORIZONTAL_ALIGNMENT_CENTER, h.size.x, 19, Color(1, 1, 1, 0.7))
	_focus_button()
	for k: String in ["pause", "camera", "sound"]:
		var r: Rect2 = rects[k]
		draw_style_box(Ui.box(Color(0.03, 0.04, 0.055, 0.55), Color(1, 1, 1, 0.16), 1, 14, 0), r)
		var c := r.get_center()
		match k:
			"pause":
				draw_rect(Rect2(c + Vector2(-12, -14), Vector2(8, 28)), white)
				draw_rect(Rect2(c + Vector2(4, -14), Vector2(8, 28)), white)
			"camera":
				draw_rect(Rect2(c + Vector2(-18, -10), Vector2(36, 24)), white, false, 3.0)
				draw_rect(Rect2(c + Vector2(-7, -16), Vector2(14, 6)), white)
				draw_arc(c + Vector2(0, 2), 7.0, 0, TAU, 24, white, 3.0, true)
			"sound":
				var tint := white if sound_on else Color(1, 1, 1, 0.45)
				draw_colored_polygon([c + Vector2(-17, -6), c + Vector2(-9, -6), c + Vector2(1, -15), c + Vector2(1, 15), c + Vector2(-9, 6), c + Vector2(-17, 6)], tint)
				if sound_on:
					draw_arc(c + Vector2(2, 0), 9.0, -0.9, 0.9, 14, tint, 3.0, true)
					draw_arc(c + Vector2(2, 0), 16.0, -0.9, 0.9, 18, tint, 3.0, true)
				else:
					draw_line(c + Vector2(7, -7), c + Vector2(20, 7), Ui.RED, 4.0, true)
					draw_line(c + Vector2(20, -7), c + Vector2(7, 7), Ui.RED, 4.0, true)


func _pedal(r: Rect2, on: bool, text: String, tint: Color) -> void:
	_plate(r, on, tint)
	var c := r.get_center()
	var w := r.size.x * 0.5 - 30.0
	var n := 4 if r.size.y > 180.0 else 3
	for i in n:
		var y := c.y - 14.0 + (i - (n - 1) * 0.5) * 24.0
		draw_line(Vector2(c.x - w, y), Vector2(c.x + w, y), Color(1, 1, 1, 0.85 if on else 0.55), 7.0, true)
	draw_string(Ui.semi(), Vector2(r.position.x, r.end.y - 16), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, Color(1, 1, 1, 0.85))


func _focus_button() -> void:
	var r: Rect2 = rects["focus"]
	var c := r.get_center() + Vector2(sin(jolt * 40.0) * jolt * 8.0, 0)
	var rad := r.size.x * 0.5 - 6.0
	var on := focus_ready or bending
	draw_circle(c, rad, Color(0.02, 0.20, 0.30, 0.60) if on else Color(0.03, 0.04, 0.055, 0.50), true, -1.0, true)
	draw_arc(c, rad - 5.0, 0, TAU, 72, Color(1, 1, 1, 0.13), 10.0, true)
	var from := -PI * 0.5
	if focus > 0.005:
		draw_arc(c, rad - 5.0, from, from + TAU * focus, 72, Ui.CYAN if on else Ui.BLUE, 10.0, true)
	# The mark where there is enough to spend.
	var m := from + TAU * Run.FOCUS_MIN
	draw_line(c + Vector2(cos(m), sin(m)) * (rad - 12.0), c + Vector2(cos(m), sin(m)) * (rad + 2.0), Color(1, 1, 1, 0.75), 3.0, true)
	var tint := Ui.CYAN if on else Color(1, 1, 1, 0.45)
	draw_colored_polygon([c + Vector2(7, -44), c + Vector2(17, -44), c + Vector2(-7, 12), c + Vector2(-17, 12)], tint)
	draw_string(Ui.bold(), c + Vector2(-60, 38), "SPLIT", HORIZONTAL_ALIGNMENT_CENTER, 120, 26, tint)


func set_focus(value: float, is_bending: bool, dt: float) -> void:
	var ready_now := value >= Run.FOCUS_MIN
	jolt = maxf(0.0, jolt - dt * 3.0)
	if absf(value - focus) > 0.004 or ready_now != focus_ready or is_bending != bending or jolt > 0.0 or mode == TILT:
		focus = value
		focus_ready = ready_now
		bending = is_bending
		queue_redraw()
