class_name Garage
extends Node3D
## The home screen: a turntable with the car, upgrades, paint and underglow, and the way out
## to the road.

signal drive

var cam: Camera3D
var visual: CarVisual
var table: Node3D
var turn := 0.6
var spin_v := 0.0
var idle := 0.0
var tilt := 0.13
var drag_from := -1
var index := 0
var root: Control
var layer: CanvasLayer
var credits_l: Label
var name_l: Label
var tag_l: Label
var stat_l: Label
var bars := {}
var tab := 0
var tab_buttons: Array[Button] = []
var shop: VBoxContainer
var go: Button
var dots: HBoxContainer
var note_l: Label
var note_t := 0.0
var sound_b: Button
var preview_paint := ""
var preview_glow := ""
var route_b: Button
var route_pic: TextureRect
var route_name: Label
var route_note: Label


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("road_par", Vector4(0, 0, 0, 0))
	add_child(Night.studio())
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, 32, 0)
	key.light_energy = 0.8
	key.light_color = Color(0.92, 0.96, 1.0)
	add_child(key)
	var floor_m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(34, 34)
	floor_m.mesh = plane
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/floor.gdshader")
	fm.set_shader_parameter("noise", load("res://assets/tex/asphalt.png"))
	floor_m.material_override = fm
	floor_m.position.y = -0.002
	add_child(floor_m)
	table = Node3D.new()
	table.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(table)
	visual = CarVisual.new()
	table.add_child(visual)
	cam = Camera3D.new()
	cam.fov = 34.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.make_current()
	index = maxi(0, Catalog.ORDER.find(Save.car))
	_ui()
	_show()
	Save.changed.connect(_panels)     # credits, what is owned, and km/h or mph


func go_back() -> void:
	for c in root.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is SettingsPanel:
			(c as SettingsPanel).go_back()
			return
		if c is RoutePanel:
			c.queue_free()
			return
	Save.save_game()
	get_tree().quit()


func current() -> String:
	return Catalog.ORDER[index]


# ---- Interface -----------------------------------------------------------------------------------
func _ui() -> void:
	layer = CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.theme = Ui.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var ins := Ui.safe_insets(root)

	# Dragging anywhere between the panels turns the car.
	var grab := Control.new()
	grab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grab.gui_input.connect(_on_grab)
	root.add_child(grab)

	var logo := HBoxContainer.new()
	logo.add_theme_constant_override("separation", 10)
	logo.position = Vector2(ins.x + 6, ins.y - 4)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.add_child(Ui.label("SPLIT", 46, Ui.WHITE, Ui.heavy()))
	logo.add_child(Ui.label("SECOND", 46, Ui.BLUE, Ui.heavy()))
	root.add_child(logo)

	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top.offset_right = -ins.z - 4
	top.offset_top = ins.y
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL, Ui.LINE, 1, 8, 16))
	purse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits_l = Ui.label("", 32, Ui.CYAN, Ui.bold())
	purse.add_child(credits_l)
	top.add_child(purse)
	sound_b = Ui.button("", func() -> void:
		Sfx.toggle()
		_show_sound(), 24)
	sound_b.custom_minimum_size = Vector2(124, 58)
	top.add_child(sound_b)
	var set_b := Ui.button("SETTINGS", func() -> void: root.add_child(SettingsPanel.new()), 24)
	set_b.custom_minimum_size = Vector2(130, 58)
	top.add_child(set_b)

	# Left: the car.
	var left := PanelContainer.new()
	left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	left.position = Vector2(ins.x, ins.y + 74)
	left.custom_minimum_size = Vector2(322, 0)
	root.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	tag_l = Ui.label("", 21, Ui.CYAN)
	lv.add_child(tag_l)
	name_l = Ui.label("", 42, Ui.WHITE, Ui.heavy())
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.custom_minimum_size.x = 286
	name_l.add_theme_constant_override("line_spacing", -8)
	lv.add_child(name_l)
	stat_l = Ui.label("", 24, Ui.GREY)
	lv.add_child(stat_l)
	for k: String in ["SPEED", "ACCEL", "GRIP", "BRAKING"]:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		row.add_child(Ui.label(k, 20, Color(1, 1, 1, 0.65)))
		var track := ColorRect.new()
		track.color = Color(1, 1, 1, 0.10)
		track.custom_minimum_size = Vector2(286, 9)
		var fill := ColorRect.new()
		fill.color = Ui.BLUE
		fill.size = Vector2(0, 9)
		track.add_child(fill)
		row.add_child(track)
		lv.add_child(row)
		bars[k] = fill

	# Under it: where to drive.
	route_b = Button.new()
	route_b.focus_mode = Control.FOCUS_NONE
	route_b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	route_b.offset_left = ins.x
	route_b.offset_right = ins.x + 322
	route_b.offset_bottom = -ins.w - 6
	route_b.offset_top = route_b.offset_bottom - 112
	for k in ["normal", "hover"]:
		route_b.add_theme_stylebox_override(k, Ui.box(Ui.PANEL, Color(Ui.BLUE, 0.7), 2, 8, 0))
	route_b.pressed.connect(func() -> void:
		Sfx.shot("tick", 0.5)
		root.add_child(RoutePanel.new()))
	root.add_child(route_b)
	route_pic = TextureRect.new()
	route_pic.position = Vector2(8, 8)
	route_pic.size = Vector2(122, 96)
	route_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	route_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	route_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route_b.add_child(route_pic)
	var hint := Ui.label("CHOOSE ROAD", 19, Ui.CYAN)
	hint.position = Vector2(142, 8)
	route_b.add_child(hint)
	route_name = Ui.label("", 28, Ui.WHITE, Ui.heavy())
	route_name.position = Vector2(142, 30)
	route_b.add_child(route_name)
	route_note = Ui.label("", 21, Ui.GREY)
	route_note.position = Vector2(142, 68)
	route_b.add_child(route_note)
	Save.changed.connect(_show_route)
	_show_route()

	# Right: the shop.
	var right := PanelContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_right = -ins.z
	right.offset_top = ins.y + 74
	right.custom_minimum_size = Vector2(392, 0)
	root.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	rv.add_child(tabs)
	var names := ["UPGRADES", "PAINT", "UNDERGLOW"]
	for i in 3:
		var b := Ui.button(names[i], func() -> void:
			tab = i
			_show_shop(), 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 54
		tabs.add_child(b)
		tab_buttons.append(b)
	shop = VBoxContainer.new()
	shop.add_theme_constant_override("separation", 7)
	rv.add_child(shop)

	# Bottom: pick a car, drive.
	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -ins.w - 6
	bottom.add_theme_constant_override("separation", 12)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	var prev := Ui.button("<", _browse.bind(-1), 44)
	prev.custom_minimum_size = Vector2(84, 88)
	bottom.add_child(prev)
	go = Ui.button("", _go, 44, true)
	go.custom_minimum_size = Vector2(330, 88)
	bottom.add_child(go)
	var next := Ui.button(">", _browse.bind(1), 44)
	next.custom_minimum_size = Vector2(84, 88)
	bottom.add_child(next)
	dots = HBoxContainer.new()
	dots.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dots.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dots.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dots.offset_bottom = -ins.w - 108
	dots.add_theme_constant_override("separation", 8)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dots)
	for i in Catalog.ORDER.size():
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(26, 5)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.add_child(d)
	note_l = Ui.label("", 28, Ui.WHITE, Ui.bold())
	note_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note_l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note_l.offset_bottom = -ins.w - 126
	note_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_l.modulate.a = 0.0
	root.add_child(note_l)
	_show_sound()


func _show_route() -> void:
	var p := Places.get_place(Save.opt("map"))
	route_pic.texture = load("res://assets/tex/map_%s.webp" % p["id"])
	route_name.text = p["name"]
	route_note.text = "%d LANES   %s" % [Save.opt("lanes"), Traffic.LEVELS[Save.opt("traffic")]["name"]]


func _show_sound() -> void:
	sound_b.text = "SFX ON" if bool(Save.opt("sfx")) else "SFX OFF"


func say(text: String, color := Ui.WHITE) -> void:
	note_l.text = text
	note_l.add_theme_color_override("font_color", color)
	note_t = 2.2


func _browse(d: int) -> void:
	index = posmod(index + d, Catalog.ORDER.size())
	if Save.owned.has(current()):
		Save.car = current()
		Save.save_game()
	spin_v = 2.4 * d
	_show()


## Rebuilds the turntable and every panel for the current car.
func _show() -> void:
	preview_paint = ""
	preview_glow = ""
	var id := current()
	var g := Save.garage(id)
	visual.setup(id, Color(str(g["paint"])), Color(str(g["glow"])), false)
	visual.set_studio(true)
	visual.set_head(0.35)
	visual.halo_mat.set_shader_parameter("head", 0.0)
	visual.halo_mat.set_shader_parameter("tail", 0.35)
	visual.ground_mat.set_shader_parameter("head", 0.0)
	visual.ground_mat.set_shader_parameter("tail", 0.0)
	for i in 2:
		visual.set_wheel(i, 0.0, 0.32)
	visual.position = Vector3(0, 0, -(float(visual.meta["z_front"]) + float(visual.meta["z_rear"])) * 0.5)
	_panels()


func _panels() -> void:
	var id := current()
	var g := Save.garage(id)
	var mine := Save.owned.has(id)
	credits_l.text = Ui.commas(Save.credits) + " CR"
	name_l.text = Catalog.display_name(id).to_upper()
	tag_l.text = Catalog.CARS[id]["tag"]
	var r := Catalog.ratings(id, g["levels"])
	stat_l.text = "%d HP    %s %s" % [int(float(r["power"]) * 1.341), Ui.speed_text(r["top"]), Ui.speed_unit()]
	for k: String in bars:
		var fill: ColorRect = bars[k]
		create_tween().tween_property(fill, "size:x", 286.0 * float(r[k]), 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var price := int(Catalog.CARS[id]["price"])
	go.text = "DRIVE" if mine else "BUY   %s CR" % Ui.commas(price)
	go.disabled = not mine and Save.credits < price
	for i in dots.get_child_count():
		(dots.get_child(i) as ColorRect).color = Ui.CYAN if i == index else (Color(1, 1, 1, 0.45) if Save.owned.has(Catalog.ORDER[i]) else Color(1, 1, 1, 0.16))
	_show_shop()


func _show_shop() -> void:
	for i in 3:
		var sb := Ui.box(Ui.BLUE if i == tab else Color(1, 1, 1, 0.06), Color.TRANSPARENT, 0)
		tab_buttons[i].add_theme_stylebox_override("normal", sb)
		tab_buttons[i].add_theme_stylebox_override("hover", sb)
	for c in shop.get_children():
		shop.remove_child(c)
		c.queue_free()
	match tab:
		0: _upgrades()
		1: _swatches("paint", Catalog.PAINTS, Catalog.PAINT_PRICE)
		2: _swatches("glow", Catalog.GLOWS, Catalog.GLOW_PRICE)


func _upgrades() -> void:
	var id := current()
	var mine := Save.owned.has(id)
	var g := Save.garage(id)
	for part in Catalog.PARTS:
		var level := int(g["levels"][part])
		var price := Catalog.upgrade_price(id, level)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v.add_theme_constant_override("separation", 0)
		v.add_child(Ui.label(Catalog.PART_NAMES[part], 26, Ui.WHITE, Ui.bold()))
		v.add_child(Ui.label(Catalog.PART_NOTES[part], 18, Ui.GREY))
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 5)
		for i in Catalog.MAX_LEVEL:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(36, 7)
			pip.color = Ui.CYAN if i < level else Color(1, 1, 1, 0.13)
			pips.add_child(pip)
		v.add_child(pips)
		row.add_child(v)
		var b := Ui.button("MAX" if price < 0 else Ui.commas(price), func() -> void:
			if Save.buy_upgrade(id, part):
				Sfx.shot("buy", 0.6)
				say("%s LEVEL %d" % [Catalog.PART_NAMES[part], level + 1], Ui.CYAN), 26)
		b.custom_minimum_size = Vector2(122, 66)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.disabled = not mine or price < 0 or Save.credits < price
		row.add_child(b)
		shop.add_child(row)
	if not mine:
		shop.add_child(Ui.label("Buy this car to upgrade it", 21, Ui.GREY))


func _swatches(key: String, colors: Array[Color], price: int) -> void:
	var id := current()
	var mine := Save.owned.has(id)
	var now := str(Save.garage(id)[key])
	var pick := preview_paint if key == "paint" else preview_glow
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	shop.add_child(grid)
	for c in colors:
		var html := c.to_html(false)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(81, 68)
		var chosen := html == (pick if pick != "" else now)
		var off := key == "glow" and c == Color.BLACK
		var sb := Ui.box(c if not off else Color(1, 1, 1, 0.05), Ui.WHITE if chosen else Color(1, 1, 1, 0.16), 4 if chosen else 1, 8)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, sb)
		if off:
			b.text = "OFF"
		b.pressed.connect(func() -> void:
			Sfx.shot("tick", 0.5)
			if key == "paint":
				preview_paint = html
				visual.set_paint(c)
			else:
				preview_glow = html
				visual.set_glow(c)
			_show_shop())
		grid.add_child(b)
	var fresh := pick != "" and pick != now
	var act := Ui.button("APPLY   %s CR" % Ui.commas(price) if fresh else "FITTED", func() -> void:
		if Save.buy_colour(id, key, pick, price):
			Sfx.shot("buy", 0.6)
			say("LOOKING SHARP", Ui.CYAN), 28)
	act.custom_minimum_size.y = 66
	act.disabled = not mine or not fresh or Save.credits < price
	shop.add_child(act)
	if not mine:
		shop.add_child(Ui.label("Buy this car to customise it", 21, Ui.GREY))


func _go() -> void:
	var id := current()
	if Save.owned.has(id):
		Save.car = id
		Save.save_game()
		drive.emit()
	elif Save.buy_car(id):
		Sfx.shot("buy", 0.9)
		say("%s IS YOURS" % Catalog.display_name(id).to_upper(), Ui.CYAN)


# ---- Turntable -----------------------------------------------------------------------------------
func _on_grab(e: InputEvent) -> void:
	if e is InputEventMouseMotion and ((e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		var m := e as InputEventMouseMotion
		turn += m.relative.x * 0.0075
		spin_v = m.relative.x * 0.0075 * 60.0
		tilt = clampf(tilt + m.relative.y * 0.0022, 0.03, 0.62)
		idle = 0.0


func _process(delta: float) -> void:
	idle += delta
	spin_v = lerpf(spin_v, 0.22 if idle > 1.2 else 0.0, 1.0 - exp(-delta * 2.2))
	turn += spin_v * delta
	table.rotation.y = turn
	# The floor glow and shadow sit still under a turning car.
	var size := root.size if root else Vector2(1280, 720)
	var wide := clampf(size.x / maxf(size.y, 1.0), 1.3, 2.4)
	var dist := lerpf(12.0, 8.4, clampf((wide - 1.6) / 0.6, 0.0, 1.0))
	var from := Vector3(0, 0.62 + sin(tilt) * dist, cos(tilt) * dist)
	cam.look_at_from_position(from, Vector3(0, 0.36, 0), Vector3.UP)
	# Shift the frame so the car sits between the panels, not under them.
	cam.h_offset = 0.18
	if note_t > 0.0:
		note_t -= delta
	note_l.modulate.a = clampf(note_t * 2.0, 0.0, 1.0)
