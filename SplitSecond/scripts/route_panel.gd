class_name RoutePanel
extends ColorRect
## Where to drive: the place, how many lanes, and how heavy the traffic is.

var cards: Array[Button] = []
var lane_b: Array[Button] = []
var load_b: Array[Button] = []
var lane_note: Label
var load_note: Label


func _ready() -> void:
	color = Color(0.01, 0.014, 0.022, 0.84)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Ui.theme()
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1100, 0)
	Hud._centre(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Ui.label("CHOOSE YOUR ROAD", 42, Ui.WHITE, Ui.heavy())
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var done := Ui.button("DONE", queue_free, 30, true)
	done.custom_minimum_size = Vector2(170, 62)
	head.add_child(done)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for i in Places.ALL.size():
		var place: Dictionary = Places.ALL[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 226)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_pick.bind("map", i))
		row.add_child(b)
		cards.append(b)
		var pic := TextureRect.new()
		pic.texture = load("res://assets/tex/map_%s.webp" % place["id"])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.offset_left = 6
		pic.offset_top = 6
		pic.offset_right = -6
		pic.offset_bottom = -78
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var n := Ui.label(place["name"], 29, Ui.WHITE, Ui.heavy())
		n.position = Vector2(14, 150)
		b.add_child(n)
		var d := Ui.label(place["note"], 19, Ui.GREY)
		d.position = Vector2(14, 188)
		b.add_child(d)

	lane_note = _group(v, "LANES", lane_b, Places.LANES.map(func(n: int) -> String: return str(n)), Places.LANES, "lanes")
	var names: Array = Traffic.LEVELS.map(func(l: Dictionary) -> String: return l["name"])
	load_note = _group(v, "TRAFFIC", load_b, names, range(names.size()), "traffic")
	_mark()


func _group(parent: Control, title: String, into: Array[Button], names: Array, values: Array, key: String) -> Label:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var l := Ui.label(title, 27, Color(Ui.WHITE, 0.85))
	l.custom_minimum_size = Vector2(120, 62)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	for i in names.size():
		var b := Ui.button(names[i], _pick.bind(key, values[i]), 28)
		b.custom_minimum_size = Vector2(0, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		into.append(b)
	var note := Ui.label("", 23, Ui.GREY)
	note.custom_minimum_size = Vector2(230, 62)
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(note)
	return note


func _pick(key: String, value: int) -> void:
	Sfx.shot("tick", 0.4)
	Save.set_opt(key, value)
	_mark()


func _mark() -> void:
	for i in cards.size():
		var on := i == int(Save.opt("map"))
		var sb := Ui.box(Color(Ui.BLUE, 0.28) if on else Color(1, 1, 1, 0.05), Ui.BLUE if on else Ui.LINE, 3 if on else 1, 7, 0)
		for k in ["normal", "hover"]:
			cards[i].add_theme_stylebox_override(k, sb)
	_light(lane_b, Places.LANES.find(int(Save.opt("lanes"))))
	_light(load_b, int(Save.opt("traffic")))
	var pay := float(Places.LANE_PAY[int(Save.opt("lanes"))])
	lane_note.text = "Points x%.1f" % pay if pay > 1.0 else "Room to weave"
	load_note.text = Traffic.LEVELS[int(Save.opt("traffic"))]["note"]


func _light(buttons: Array[Button], chosen: int) -> void:
	for i in buttons.size():
		var on := i == chosen
		var sb := Ui.box(Ui.BLUE if on else Color(1, 1, 1, 0.06), Color.TRANSPARENT if on else Ui.LINE, 0 if on else 1)
		buttons[i].add_theme_stylebox_override("normal", sb)
		buttons[i].add_theme_stylebox_override("hover", sb)
