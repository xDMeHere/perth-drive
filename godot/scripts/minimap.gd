extends Control
## Street map around the player. Forward always points up.

@export var metres_across := 420.0

var target: Node3D
var traffic: Traffic
var police: Node
var net: Net
var nav: SatNav
var jobs: Jobs
var _cells: Dictionary = {}   # 250 m square -> [[points, width, colour], ...]


func _ready() -> void:
	clip_contents = true
	for w in MapData.ways:
		var ids: PackedInt32Array = w.nodes
		var foot: bool = w.cls == "pedestrian"
		var minor: bool = w.cls == "service"
		var style := [3.0 if foot or minor else maxf(w.width, 5.0), Color(0.45, 0.5, 0.55) if foot or minor else Color(0.95, 0.8, 0.45) if w.cls in ["motorway", "trunk"] else Color(0.86, 0.89, 0.92)]
		var pts := PackedVector2Array()
		var cell := Vector2i.MAX
		for i in ids:
			var p := Vector2(MapData.nodes[i].x, MapData.nodes[i].z)
			pts.append(p)
			var c := Vector2i((p / 250.0).floor())
			if c != cell:
				if pts.size() > 1:
					_cells.get_or_add(cell, []).append([pts, style[0], style[1]])
					pts = PackedVector2Array([p])
				cell = c
		if pts.size() > 1:
			_cells.get_or_add(cell, []).append([pts, style[0], style[1]])


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.09, 0.12, 0.78))
	if target == null:
		return
	var t := target.get_global_transform_interpolated()
	var at := Vector2(t.origin.x, t.origin.z)
	var s := size.x / metres_across
	var turn := atan2(t.basis.z.x, t.basis.z.z) - PI
	draw_set_transform(size * 0.5 - (at * s).rotated(turn), turn, Vector2(s, s))
	var reach := metres_across * 0.72
	var lo := Vector2i(((at - Vector2(reach, reach)) / 250.0).floor()) - Vector2i.ONE
	var hi := Vector2i(((at + Vector2(reach, reach)) / 250.0).floor()) + Vector2i.ONE
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for l in _cells.get(Vector2i(x, y), []):
				draw_polyline(l[0], l[2], l[1])
	if nav and nav.active:
		var line := PackedVector2Array()
		for i in range(maxi(nav._on - 2, 0), mini(nav._on + 90, nav.route.size())):
			line.append(Vector2(nav.route[i].x, nav.route[i].z))
		if line.size() > 1:
			draw_polyline(line, Color(0.2, 0.55, 1.0), 9.0)
	if traffic:
		for c in traffic.cars:
			draw_circle(Vector2(c.global_position.x, c.global_position.z), 4.0, Color(0.35, 0.75, 1.0))
	if net:
		for c in net.near_cars():
			draw_circle(Vector2(c.global_position.x, c.global_position.z), 4.0, Color(0.35, 0.75, 1.0))
		for p in net.friend_positions():
			draw_circle(Vector2(p.x, p.z), 8.0, Color(0.3, 1.0, 0.45))
	if jobs:
		for r in jobs.rivals:
			draw_circle(Vector2(r.global_position.x, r.global_position.z), 7.0, Color(1.0, 0.5, 0.1))
		if jobs.target.is_finite():
			# Kept on the edge of the map while it is further away.
			var q := Vector2(jobs.target.x, jobs.target.z)
			q = at + (q - at).limit_length(metres_across * 0.46)
			draw_circle(q, 11.0, Color(0.1, 0.07, 0.02))
			draw_circle(q, 8.0, Look.GOLD)
	if police:
		var flash := Color(1, 0.15, 0.15) if Time.get_ticks_msec() % 500 < 250 else Color(0.25, 0.4, 1)
		for p in police.blips():
			draw_circle(Vector2(p.x, p.z), 7.0, flash)
	draw_set_transform(size * 0.5)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -10), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]), Color(1, 0.35, 0.2))
