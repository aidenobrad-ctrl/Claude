class_name SettingsPanel
extends ColorRect
## Settings, over the garage or the pause menu.


func _ready() -> void:
	color = Color(0.01, 0.014, 0.022, 0.80)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Ui.theme()
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(980, 0)
	Hud._centre(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Ui.label("SETTINGS", 42, Ui.WHITE, Ui.heavy())
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var done := Ui.button("DONE", queue_free, 30, true)
	done.custom_minimum_size = Vector2(170, 62)
	head.add_child(done)

	_choice(v, "Steering", "steer_mode", ["BUTTONS", "SLIDER", "TILT"], [0, 1, 2])
	_slider(v, "Steering strength", "steer_sens", 0.5, 1.6)
	_slider(v, "Screen shake", "shake", 0.0, 1.5)
	var two := GridContainer.new()
	two.columns = 2
	two.add_theme_constant_override("h_separation", 34)
	two.add_theme_constant_override("v_separation", 12)
	v.add_child(two)
	_choice(two, "Auto gas", "auto_gas", ["OFF", "ON"], [false, true], 170)
	_choice(two, "Lane assist", "assist", ["OFF", "ON"], [false, true], 170)
	_choice(two, "Speed", "mph", ["KM/H", "MPH"], [false, true], 170)
	_choice(two, "Vibration", "haptics", ["OFF", "ON"], [false, true], 170)
	_choice(two, "Sound effects", "sfx", ["OFF", "ON"], [false, true], 170)
	var cheat := Ui.button("ENTER A CODE", func() -> void: add_child(CheatPanel.new()), 25)
	cheat.name = "cheat"
	cheat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(two, "Cheat codes", 170).add_child(cheat)
	_choice(v, "Graphics", "quality", ["AUTO", "LOW", "MEDIUM", "HIGH"], [0, 1, 2, 3])


## The phone's back button: out of the cheat codes first, then out of here.
func go_back() -> void:
	for c in get_children():
		if c is CheatPanel:
			(c as CheatPanel).close()
			return
	queue_free()


func _row(parent: Control, title: String, w := 250) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := Ui.label(title, 27, Color(Ui.WHITE, 0.85))
	l.custom_minimum_size = Vector2(w, 58)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h


func _slider(parent: Control, title: String, key: String, low: float, high: float) -> void:
	var row := _row(parent, title)
	var s := HSlider.new()
	s.name = key
	s.min_value = low
	s.max_value = high
	s.step = 0.05
	s.value = float(Save.opt(key))
	s.custom_minimum_size = Vector2(0, 54)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var says := func(x: float) -> String: return "OFF" if x < 0.01 else "%d%%" % int(round(x * 100.0))
	var pct := Ui.label(says.call(s.value), 26, Ui.CYAN)
	pct.custom_minimum_size.x = 76
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float) -> void: pct.text = says.call(x))
	s.drag_ended.connect(func(_c: bool) -> void: Save.set_opt(key, s.value))
	row.add_child(s)
	row.add_child(pct)


func _choice(parent: Control, title: String, key: String, names: Array, values: Array, w := 250) -> void:
	var h := _row(parent, title, w)
	var buttons: Array[Button] = []
	for i in names.size():
		var value: Variant = values[i]
		var b := Ui.button(names[i], func() -> void:
			Save.set_opt(key, value)
			if key == "sfx":
				Sfx.set_muted(not bool(value))
			_mark(buttons, values, key), 25)
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		buttons.append(b)
	_mark(buttons, values, key)


func _mark(buttons: Array[Button], values: Array, key: String) -> void:
	for i in buttons.size():
		var on: bool = Save.opt(key) == values[i]
		var sb := Ui.box(Ui.BLUE if on else Color(1, 1, 1, 0.06), Color.TRANSPARENT if on else Ui.LINE, 0 if on else 1)
		buttons[i].add_theme_stylebox_override("normal", sb)
		buttons[i].add_theme_stylebox_override("hover", sb)
