class_name Look
extends RefCounted
## The colours and button styles shared by every screen.

const INK := Color(0.05, 0.075, 0.11)
const GOLD := Color(1.0, 0.76, 0.24)
const SKY := Color(0.36, 0.74, 1.0)
const GOOD := Color(0.45, 0.95, 0.55)
const BAD := Color(1.0, 0.42, 0.35)
const SOFT := Color(0.72, 0.8, 0.88)


static func box(c: Color, r := 10, pad := 12.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(r)
	b.content_margin_left = pad
	b.content_margin_right = pad
	b.content_margin_top = pad * 0.55
	b.content_margin_bottom = pad * 0.55
	return b


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Avenir Next", "Segoe UI", "Helvetica Neue", "Noto Sans", "sans-serif"])
	f.font_weight = 600
	t.default_font = f
	var rest := box(Color(0.13, 0.19, 0.27, 0.95), 8, 16)
	var over := box(Color(0.19, 0.29, 0.41, 0.98), 8, 16)
	var down := box(Color(0.95, 0.66, 0.16), 8, 16)
	var focus := box(Color(0, 0, 0, 0), 8, 16)
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = GOLD
	var off := box(Color(0.1, 0.13, 0.17, 0.7), 8, 16)
	for k in ["Button", "OptionButton"]:
		t.set_stylebox("normal", k, rest)
		t.set_stylebox("hover", k, over)
		t.set_stylebox("pressed", k, down)
		t.set_stylebox("focus", k, focus)
		t.set_stylebox("disabled", k, off)
		t.set_color("font_color", k, Color(0.93, 0.96, 1.0))
		t.set_color("font_pressed_color", k, INK)
		t.set_color("font_disabled_color", k, Color(0.5, 0.56, 0.62))
	t.set_stylebox("normal", "LineEdit", box(Color(0.03, 0.05, 0.08, 0.9), 8, 12))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("panel", "PanelContainer", box(Color(0.045, 0.07, 0.105, 0.94), 14, 18))
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	return t


static func label(text: String, px: int, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", c)
	return l


static func dollars(n: int) -> String:
	var s := str(absi(n))
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return ("-$" if n < 0 else "$") + s


## Styles stop at a CanvasLayer, so every control directly under one gets the theme itself.
static func dress(root: Node) -> void:
	var t := theme()
	for layer in root.find_children("*", "CanvasLayer", true, false):
		for c in layer.get_children():
			if c is Control:
				c.theme = t
