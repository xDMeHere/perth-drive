class_name NavPanel
extends Control
## The sat nav box at the top of the screen: arrow, distance, street, and time left.

var nav: SatNav


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	visible = nav != null and nav.active
	if visible:
		queue_redraw()


func _draw() -> void:
	var w := 470.0
	var at := Vector2((size.x - w) / 2, 64)
	draw_style_box(_box(), Rect2(at, Vector2(w, 88)))
	var f := ThemeDB.fallback_font
	if nav.next_turn:
		_arrow(at + Vector2(44, 44), nav.next_turn.kind)
		draw_string(f, at + Vector2(88, 38), SatNav.metres(nav.next_turn.metres), HORIZONTAL_ALIGNMENT_LEFT, w - 100, 28, Color.WHITE)
		draw_string(f, at + Vector2(88, 66), nav.next_turn.text, HORIZONTAL_ALIGNMENT_LEFT, w - 100, 19, Color(0.86, 0.93, 1.0))
	var mins := maxi(1, roundi(nav.seconds_left / 60.0))
	draw_string(f, at + Vector2(w - 170, 34), "%s  ·  %d min" % [SatNav.metres(nav.metres_left), mins], HORIZONTAL_ALIGNMENT_RIGHT, 156, 17, Color(0.6, 1.0, 0.7))


func _box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.03, 0.16, 0.3, 0.88)
	b.set_corner_radius_all(12)
	return b


func _arrow(c: Vector2, kind: String) -> void:
	var col := Color.WHITE
	if kind == "arrive":
		draw_circle(c, 15, Color(1, 0.35, 0.2))
		draw_circle(c, 6, col)
		return
	var turn: float = {left = -90.0, right = 90.0, slight_left = -40.0, slight_right = 40.0, keep_left = -40.0, keep_right = 40.0, u = 180.0}.get(kind, 0.0)
	if kind == "u":
		draw_arc(c + Vector2(0, -6), 11, PI, TAU, 16, col, 6.0)
		draw_line(c + Vector2(11, -6), c + Vector2(11, 22), col, 6.0)
		_head(c + Vector2(-11, 10), 180.0, col)
		draw_line(c + Vector2(-11, -6), c + Vector2(-11, 4), col, 6.0)
		return
	draw_line(c + Vector2(0, 24), c + Vector2(0, 0), col, 6.0)
	var d := Vector2.UP.rotated(deg_to_rad(turn))
	draw_line(c + Vector2(0, 1), c + d * 14, col, 6.0)
	_head(c + d * 16, turn, col)


func _head(p: Vector2, deg: float, col: Color) -> void:
	var a := deg_to_rad(deg)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11).rotated(a), p + Vector2(11, 5).rotated(a), p + Vector2(-11, 5).rotated(a)]), col)
