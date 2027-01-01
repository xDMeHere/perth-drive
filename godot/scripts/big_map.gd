class_name BigMap
extends Control
## Full-screen map of the whole game. Drag to move, scroll to zoom, click a spot to drive to it or start from it.

const PAPER := Rect2(-2000, -1250, 7500, 13750)   # area the picture covers, in metres
const COLOURS := {motorway = Color(0.98, 0.66, 0.25), trunk = Color(0.98, 0.78, 0.4), primary = Color(0.99, 0.88, 0.55), secondary = Color(1.0, 0.95, 0.72)}

var main: Node3D
var nav: SatNav
var at := Vector2(0, 0)           # metres, at the middle of the screen
var zoom := 0.1                   # pixels per metre
var picked := Vector3.INF
var first_time := false

var _drag := false
var _moved := 0.0
var _ways := {}                   # 500 m square -> [[points, width, class, name, length], ...]
var _streets := {}                # lower-case name -> {name, where: [[suburb, point], ...]}
var _paper: Texture2D
var _panel := PanelContainer.new()
var _panel_title := Label.new()
var _drive := Button.new()
var _start := Button.new()
var _stop := Button.new()
var _search := LineEdit.new()
var _list := VBoxContainer.new()
var _title := Label.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	_paper = load("res://map/paper.png")
	var spots := {}
	for w in MapData.ways:
		if w.cls == "pedestrian":
			continue
		var pts := PackedVector2Array()
		var cell := Vector2i.MAX
		var run := 0.0
		for i in w.nodes:
			var p := Vector2(MapData.nodes[i].x, MapData.nodes[i].z)
			if pts:
				run += pts[-1].distance_to(p)
			pts.append(p)
			var c := Vector2i((p / 500.0).floor())
			if c != cell:
				if pts.size() > 1:
					_ways.get_or_add(cell, []).append([pts, w.width, w.cls.trim_suffix("_link"), w.name, run])
					pts = PackedVector2Array([p])
					run = 0.0
				cell = c
		if pts.size() > 1:
			_ways.get_or_add(cell, []).append([pts, w.width, w.cls.trim_suffix("_link"), w.name, run])
		if w.name:
			@warning_ignore("integer_division")
			var mid: Vector3 = MapData.nodes[w.nodes[w.nodes.size() / 2]]
			var s: Dictionary = _streets.get_or_add(w.name.to_lower(), {name = w.name, where = []})
			var sub: String = spots.get_or_add(Vector2i(roundi(mid.x / 250.0), roundi(mid.z / 250.0)), MapData.suburb(mid))
			if not s.where.any(func(q: Array) -> bool: return q[0] == sub):
				s.where.append([sub, mid])
	_title.text = "MAP"
	_title.position = Vector2(28, 18)
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(_title)
	_search.placeholder_text = "Find a street, suburb or place"
	_search.position = Vector2(28, 64)
	_search.size = Vector2(340, 42)
	_search.text_changed.connect(_look_up)
	_search.text_submitted.connect(func(_t: String) -> void:
		if _list.get_child_count():
			_list.get_child(0).pressed.emit())
	add_child(_search)
	_list.position = Vector2(28, 112)
	_list.custom_minimum_size.x = 340
	add_child(_list)
	var hint := Label.new()
	hint.text = "Click a spot, then choose.   Drag: move    Scroll: zoom    M or Esc: close"
	hint.add_theme_constant_override("outline_size", 6)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(hint)
	hint.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 24)
	var b := VBoxContainer.new()
	_panel_title.add_theme_font_size_override("font_size", 20)
	b.add_child(_panel_title)
	for q in [[_drive, "Drive there (sat nav)", _on_drive], [_start, "Start here", _on_start], [_stop, "Stop the sat nav", _on_stop]]:
		q[0].text = q[1]
		q[0].custom_minimum_size = Vector2(250, 40)
		q[0].pressed.connect(q[2])
		b.add_child(q[0])
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	m.add_child(b)
	_panel.add_child(m)
	_panel.visible = false
	add_child(_panel)
	nav.changed.connect(queue_redraw)
	visible = false


func open(starting := false) -> void:
	first_time = starting
	_title.text = "WHERE DO YOU WANT TO START?" if starting else "MAP"
	var p: Vector3 = main.player().global_position
	at = Vector2(p.x, p.z)
	zoom = 0.16
	if starting:
		at = PAPER.get_center()
		zoom = size.y / PAPER.size.y * 1.0
	_pick(Vector3.INF, "")
	_search.text = ""
	_look_up("")
	visible = true
	main.pause_controls(true)
	main.hold(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	first_time = false
	main.hold(false)
	main.pause_controls(main.jobs.stage in ["line_up", "count"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func to_screen(p: Vector2) -> Vector2:
	return (p - at) * zoom + size / 2


func to_map(p: Vector2) -> Vector2:
	return (p - size / 2) / zoom + at


func _pick(p: Vector3, called: String) -> void:
	picked = p
	_panel.visible = p.is_finite()
	if not p.is_finite():
		return
	_panel_title.text = called
	_drive.visible = not first_time
	_start.text = "Start here"
	_start.visible = first_time or not main.career.on or not main.jobs.job and main.police.stars == 0
	_stop.visible = nav.active
	_panel.reset_size()
	_place_panel()


func _place_panel() -> void:
	var s := to_screen(Vector2(picked.x, picked.z)) + Vector2(22, -40)
	_panel.position = s.clamp(Vector2(8, 8), (size - _panel.size - Vector2(8, 8)).max(Vector2(8, 8)))


func _on_drive() -> void:
	nav.go(picked, _panel_title.text)
	close()


func _on_start() -> void:
	main.start_at(picked)
	close()


func _on_stop() -> void:
	nav.stop()
	_pick(Vector3.INF, "")


func describe(p: Vector3) -> String:
	var r := MapData.nearest_road(p, 4, true)
	return (r.name + ", " if r and r.distance < 120.0 else "") + MapData.suburb(p)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			_zoom_by(1.18 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.18, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = true
				_moved = 0.0
				_search.release_focus()
			else:
				_drag = false
				if _moved < 6.0:
					click(e.position)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative.length()
		at -= e.relative / zoom
		_place_panel()
		accept_event()
	elif e is InputEventMagnifyGesture:
		_zoom_by(e.factor, e.position)
	elif e is InputEventPanGesture:
		at += e.delta * 12.0 / zoom
		_place_panel()


func _zoom_by(f: float, about: Vector2) -> void:
	var m := to_map(about)
	zoom = clampf(zoom * f, 0.05, 3.0)
	at = (m - (about - size / 2) / zoom).clamp(PAPER.position, PAPER.end)
	_place_panel()


func click(s: Vector2) -> void:
	for i in MapData.spawns.size():
		var q: Array = MapData.spawns[i].position
		if to_screen(Vector2(q[0], q[2])).distance_to(s) < 14.0:
			_pick(Vector3(q[0], q[1], q[2]), MapData.spawns[i].name)
			return
	var m := to_map(s)
	var r := MapData.nearest_road(Vector3(m.x, 10, m.y), 6, false, true)
	if r.is_empty():
		_pick(Vector3.INF, "")
		return
	_pick(r.point, describe(r.point))


func _look_up(t: String) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	t = t.strip_edges().to_lower()
	if t.length() < 2:
		return
	var found := []
	for s in MapData.spawns:
		if s.name.to_lower().contains(t):
			found.append([s.name, Vector3(s.position[0], s.position[1], s.position[2])])
	for s in MapData.suburbs:
		if s[0].to_lower().contains(t):
			found.append([s[0] + " (suburb)", Vector3(s[1], 10, s[2])])
	for begins in [true, false]:
		for k in _streets:
			if found.size() > 9:
				break
			if k.begins_with(t) == begins and k.contains(t):
				for w in _streets[k].where:
					found.append(["%s, %s" % [_streets[k].name, w[0]], w[1]])
	for f in found.slice(0, 9):
		var b := Button.new()
		b.text = f[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 34
		b.pressed.connect(func() -> void:
			var r := MapData.nearest_road(f[1], 8, false, true)
			at = Vector2(f[1].x, f[1].z)
			zoom = maxf(zoom, 0.45)
			_look_up("")
			_search.release_focus()
			if r:
				_pick(r.point, f[0].trim_suffix(" (suburb)")))
		_list.add_child(b)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.2, 0.24))
	draw_texture_rect(_paper, Rect2(to_screen(PAPER.position), PAPER.size * zoom), false)
	var lo := Vector2i((to_map(Vector2.ZERO) / 500.0).floor()) - Vector2i.ONE
	var hi := Vector2i((to_map(size) / 500.0).floor()) + Vector2i.ONE
	var f := ThemeDB.fallback_font
	var drawn := []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for w in _ways.get(Vector2i(x, y), []):
				var big: bool = COLOURS.has(w[2])
				if not big and (w[2] == "service" and zoom < 0.35 or zoom < 0.09 and w[2] != "tertiary"):
					continue
				drawn.append(w)
	draw_set_transform(size / 2 - at * zoom, 0.0, Vector2(zoom, zoom))
	drawn.sort_custom(func(a, b): return _order(a[2]) < _order(b[2]))
	if zoom > 0.25:
		for w in drawn:
			draw_polyline(w[0], Color(0.42, 0.45, 0.48), maxf(w[1], 1.3 / zoom) + 1.6 / zoom)
	for w in drawn:
		var wide: float = maxf(w[1], (2.4 if COLOURS.has(w[2]) else 1.1) / zoom)
		draw_polyline(w[0], COLOURS.get(w[2], Color(0.97, 0.97, 0.95) if w[2] != "service" else Color(0.84, 0.84, 0.82)), wide)
	if nav.active and nav.route.size() > 1:
		var line := PackedVector2Array()
		for p in nav.route:
			line.append(Vector2(p.x, p.z))
		draw_polyline(line, Color(0.05, 0.2, 0.65), 8.0 / zoom)
		draw_polyline(line, Color(0.2, 0.55, 1.0), 5.0 / zoom)
	draw_set_transform(Vector2.ZERO)
	if zoom > 0.42:
		var used: Array[Rect2] = []
		for w in drawn:
			if w[3] == "" or w[4] * zoom < 60.0:
				continue
			@warning_ignore("integer_division")
			var k: int = w[0].size() / 2
			var p := to_screen(w[0][k])
			var d: Vector2 = w[0][mini(k + 1, w[0].size() - 1)] - w[0][k - 1]
			var long := f.get_string_size(w[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var box := Rect2(p - Vector2(long / 2, 24), Vector2(long, 48))
			if long > w[4] * zoom * 1.5 or used.any(func(r: Rect2) -> bool: return r.intersects(box)):
				continue
			used.append(box)
			var a := d.angle()
			if absf(a) > PI / 2:
				a += PI
			draw_set_transform(p, a)
			draw_string_outline(f, Vector2(-long / 2, 4.5), w[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color.WHITE)
			draw_string(f, Vector2(-long / 2, 4.5), w[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.15, 0.17, 0.2))
		draw_set_transform(Vector2.ZERO)
	# Names are left out where they would cover one another.
	var taken: Array[Rect2] = []
	for s in MapData.spawns:
		var p := to_screen(Vector2(s.position[0], s.position[2]))
		draw_circle(p, 8, Color.WHITE)
		draw_circle(p, 6, Color(0.1, 0.5, 0.85))
		if (zoom > 0.3 or first_time) and _free_spot(taken, p + Vector2(0, -16), s.name, 13):
			_label(p + Vector2(0, -16), s.name, 13, Color(0.02, 0.25, 0.5))
	if zoom < 0.9:
		for s in MapData.suburbs:
			var p := to_screen(Vector2(s[1], s[2]))
			if _free_spot(taken, p, s[0].to_upper(), 15 if zoom > 0.1 else 12):
				_label(p, s[0].to_upper(), 15 if zoom > 0.1 else 12, Color(0.2, 0.24, 0.36))
	if main.net.online:
		for fr in main.net.friends.values():
			if fr.heard:
				var q: Vector3 = fr.walker.global_position if fr.on_foot else fr.car.global_position
				draw_circle(to_screen(Vector2(q.x, q.z)), 8, Color(0.1, 0.75, 0.3))
				_label(to_screen(Vector2(q.x, q.z)) + Vector2(0, -16), fr.name, 14, Color(0.0, 0.35, 0.1))
	if main.career.on:
		for q in main.jobs.places:
			if not q[0] in main.career.data.found:
				var c := to_screen(Vector2(q[1].x, q[1].z))
				draw_circle(c, 7, Color(0.15, 0.1, 0.02))
				draw_circle(c, 5, Look.GOLD)
	if main.jobs.target.is_finite():
		_pin(to_screen(Vector2(main.jobs.target.x, main.jobs.target.z)), Color(0.95, 0.6, 0.05))
	if nav.active:
		_pin(to_screen(Vector2(nav.goal.x, nav.goal.z)), Color(0.85, 0.15, 0.1))
	if picked.is_finite():
		_pin(to_screen(Vector2(picked.x, picked.z)), Color(0.1, 0.35, 0.9))
	var me: Node3D = main.player()
	var t := to_screen(Vector2(me.global_position.x, me.global_position.z))
	draw_set_transform(t, atan2(-me.global_basis.z.z, -me.global_basis.z.x) + PI / 2 + PI)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -15), Vector2(11, 12), Vector2(0, 6), Vector2(-11, 12)]), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(8, 9), Vector2(0, 4), Vector2(-8, 9)]), Color(1, 0.3, 0.15))
	draw_set_transform(Vector2.ZERO)
	draw_string_outline(f, size - Vector2(340, 14), MapData_CREDIT, HORIZONTAL_ALIGNMENT_RIGHT, 326, 13, 4, Color.WHITE)
	draw_string(f, size - Vector2(340, 14), MapData_CREDIT, HORIZONTAL_ALIGNMENT_RIGHT, 326, 13, Color(0.1, 0.1, 0.1))


const MapData_CREDIT := "Map data © OpenStreetMap contributors, Microsoft, ODbL"


func _order(c: String) -> int:
	return ["service", "residential", "tertiary", "secondary", "primary", "trunk", "motorway"].find(c)


func _pin(p: Vector2, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-9, -18), p + Vector2(9, -18)]), c)
	draw_circle(p + Vector2(0, -22), 11, c)
	draw_circle(p + Vector2(0, -22), 4.5, Color.WHITE)


func _label(p: Vector2, text: String, px: int, c: Color) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string_outline(f, p - Vector2(w / 2, -4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(1, 1, 1, 0.9))
	draw_string(f, p - Vector2(w / 2, -4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


func _free_spot(taken: Array[Rect2], p: Vector2, text: String, font_size: int) -> bool:
	var half := Vector2(text.length() * font_size * 0.32, font_size * 0.7)
	var box := Rect2(p - half, half * 2.0)
	if taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
		return false
	taken.append(box)
	return true
