class_name Ui
## The look of the interface: matte black, #2b8dfb and cyan, Barlow Condensed.

const BLACK := Color("0a0c10")
const PANEL := Color(0.035, 0.042, 0.055, 0.90)
const LINE := Color(1, 1, 1, 0.09)
const BLUE := Color("2b8dfb")
const CYAN := Color("28e0ff")
const RED := Color("ff4350")
const WHITE := Color("eef3fa")
const GREY := Color("8d97a6")
const DIM := Color(1, 1, 1, 0.07)

static var _theme: Theme


static func semi() -> Font:
	return load("res://assets/fonts/barlow-condensed-latin-600-normal.woff2")


static func medium() -> Font:
	return load("res://assets/fonts/barlow-condensed-latin-500-normal.woff2")


static func bold() -> Font:
	return load("res://assets/fonts/barlow-condensed-latin-700-italic.woff2")


static func heavy() -> Font:
	return load("res://assets/fonts/barlow-condensed-latin-800-italic.woff2")


static func box(fill: Color, border := Color.TRANSPARENT, width := 0, radius := 5, pad := 12.0, skew := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + absf(skew) * 20.0
	s.content_margin_right = pad + absf(skew) * 20.0
	s.content_margin_top = pad * 0.5
	s.content_margin_bottom = pad * 0.5
	s.skew = Vector2(skew, 0)
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = semi()
	t.default_font_size = 24
	t.set_color("font_color", "Label", WHITE)
	for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.32))
	t.set_stylebox("normal", "Button", box(Color(1, 1, 1, 0.07), LINE, 1))
	t.set_stylebox("hover", "Button", box(Color(1, 1, 1, 0.07), LINE, 1))
	t.set_stylebox("pressed", "Button", box(Color(BLUE, 0.45), BLUE, 1))
	t.set_stylebox("disabled", "Button", box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.05), 1))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 1, 8, 18))
	t.set_stylebox("panel", "Panel", box(PANEL, LINE, 1, 8, 18))
	t.set_stylebox("normal", "LineEdit", box(Color(1, 1, 1, 0.07), Color(BLUE, 0.7), 2, 5, 16))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, BLUE, 2, 5, 16))
	t.set_color("font_color", "LineEdit", WHITE)
	t.set_color("font_placeholder_color", "LineEdit", GREY)
	t.set_color("caret_color", "LineEdit", CYAN)
	t.set_color("selection_color", "LineEdit", Color(BLUE, 0.5))
	t.set_constant("caret_width", "LineEdit", 3)
	var groove := box(Color(1, 1, 1, 0.12), Color.TRANSPARENT, 0, 4, 0)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", groove)
	var fill := box(BLUE, Color.TRANSPARENT, 0, 4, 0)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _disc(30, WHITE)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	t.set_icon("grabber_disabled", "HSlider", knob)
	_theme = t
	return t


static func _disc(size: int, c: Color) -> ImageTexture:
	var im := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			im.set_pixel(x, y, Color(c, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(im)


static func label(text: String, size := 24, color := WHITE, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, action: Callable, size := 26, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	if primary:
		b.add_theme_font_override("font", heavy())
		b.add_theme_stylebox_override("normal", box(BLUE, Color.TRANSPARENT, 0, 5, 18, 0.18))
		b.add_theme_stylebox_override("hover", box(BLUE, Color.TRANSPARENT, 0, 5, 18, 0.18))
		b.add_theme_stylebox_override("pressed", box(CYAN, Color.TRANSPARENT, 0, 5, 18, 0.18))
		b.add_theme_stylebox_override("disabled", box(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 0, 5, 18, 0.18))
	b.pressed.connect(func() -> void:
		Sfx.shot("tick", 0.5)
		action.call())
	return b


static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return ("-" if n < 0 else "") + out


static func speed_text(ms: float) -> String:
	return str(int(round(ms * (2.23694 if bool(Save.opt("mph")) else 3.6))))


static func speed_unit() -> String:
	return "MPH" if bool(Save.opt("mph")) else "KM/H"


static func distance_text(m: float) -> String:
	return "%.1f MI" % (m / 1609.34) if bool(Save.opt("mph")) else "%.1f KM" % (m / 1000.0)


## Insets that keep controls clear of notches and rounded corners, in UI units:
## (left, top, right, bottom).
static func safe_insets(c: Control) -> Vector4:
	var win := Vector2(DisplayServer.window_get_size())
	var vp := c.get_viewport_rect().size
	if win.x <= 0.0 or not OS.has_feature("mobile"):
		return Vector4(20, 14, 20, 14)
	var safe := DisplayServer.get_display_safe_area()
	var k := vp.x / win.x
	return Vector4(
		clampf(safe.position.x * k, 20.0, 120.0), clampf(safe.position.y * k, 14.0, 60.0),
		clampf((win.x - safe.end.x) * k, 20.0, 120.0), clampf((win.y - safe.end.y) * k, 14.0, 60.0))
