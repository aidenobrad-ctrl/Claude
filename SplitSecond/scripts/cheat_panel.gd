class_name CheatPanel
extends ColorRect
## Where cheat codes are typed. It sits at the top of the screen, clear of the phone's keyboard.

var code: LineEdit
var note: Label
var purse: Label


func _ready() -> void:
	color = Color(0.01, 0.014, 0.022, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.offset_top = Ui.safe_insets(self).y
	p.custom_minimum_size = Vector2(760, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	v.add_child(head)
	var t := Ui.label("CHEAT CODES", 42, Ui.WHITE, Ui.heavy())
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	purse = Ui.label("", 30, Ui.CYAN, Ui.bold())
	head.add_child(purse)
	var done := Ui.button("DONE", close, 30, true)
	done.custom_minimum_size = Vector2(170, 62)
	head.add_child(done)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	code = LineEdit.new()
	code.placeholder_text = "Type a code"
	code.max_length = 24
	code.context_menu_enabled = false
	code.custom_minimum_size.y = 66
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.add_theme_font_size_override("font_size", 34)
	code.text_submitted.connect(func(_t: String) -> void: enter())
	row.add_child(code)
	var go := Ui.button("ENTER", enter, 30)
	go.custom_minimum_size = Vector2(170, 66)
	row.add_child(go)
	note = Ui.label("", 27, Ui.GREY)
	v.add_child(note)
	_show_purse()
	code.edit()       # brings the keyboard up straight away
	print("split second: cheat codes")   # ci/smoke.sh looks for this


func enter() -> void:
	var r := Cheats.enter(code.text)
	note.text = r["text"]
	note.add_theme_color_override("font_color", Ui.CYAN if r["ok"] else Ui.RED)
	if r["ok"]:
		Sfx.shot("buy", 0.6)
		code.clear()
	_show_purse()


func close() -> void:
	code.unedit()
	queue_free()


func _show_purse() -> void:
	purse.text = Ui.commas(Save.credits) + " CR"
