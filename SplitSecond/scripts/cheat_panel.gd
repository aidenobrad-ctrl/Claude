class_name CheatPanel
extends ColorRect
## Where cheat codes are typed. It has keys of its own: Android's keyboard would cover half the
## screen, and never appears at all while a Bluetooth keyboard is connected.

const ROWS: Array[String] = ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"]

var code: LineEdit
var keys := {}                    # character -> Button, and "delete"
var note: Label
var purse: Label


func _ready() -> void:
	color = Color(0.01, 0.014, 0.022, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(980, 0)
	Hud._centre(self, p)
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
	code.virtual_keyboard_enabled = false
	code.custom_minimum_size.y = 66
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.add_theme_font_size_override("font_size", 34)
	code.text_submitted.connect(func(_t: String) -> void: enter())
	row.add_child(code)
	var go := Ui.button("ENTER", enter, 30)
	go.custom_minimum_size = Vector2(170, 66)
	row.add_child(go)
	keys["enter"] = go
	note = Ui.label("", 27, Ui.GREY)
	v.add_child(note)
	for line in ROWS:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		for ch in line:
			_key(h, ch, ch, 86, func() -> void: code.insert_text_at_caret(ch))
		if line == ROWS[-1]:
			_key(h, "delete", "DELETE", 180, func() -> void: code.delete_char_at_caret())
	_show_purse()
	code.edit()       # for a real keyboard, if there is one
	print("split second: cheat codes")   # ci/smoke.sh looks for this


func _key(row: Control, id: String, text: String, width: float, action: Callable) -> void:
	var b := Ui.button(text, action, 34 if text.length() == 1 else 26)
	b.custom_minimum_size = Vector2(width, 74)
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	row.add_child(b)
	keys[id] = b


## Buttons only notice one finger at a time. Two quick thumbs overlap, so see to the others here.
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null or not t.pressed or t.index == 0:
		return
	for id: String in keys:
		var b: Button = keys[id]
		if b.get_global_rect().has_point(t.position):
			b.pressed.emit()
			return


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
