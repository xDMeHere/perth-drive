class_name SatNav
extends Node
## Finds the quickest legal way along the real road network and gives turn-by-turn directions.

signal changed
signal arrived

const SPEED := {motorway = 95.0, trunk = 65.0, primary = 58.0, secondary = 55.0, tertiary = 48.0, residential = 38.0, unclassified = 38.0, living_street = 15.0, service = 14.0, busway = 5.0, motorway_link = 60.0, trunk_link = 45.0, primary_link = 40.0, secondary_link = 40.0, tertiary_link = 40.0}
const FASTEST := 95.0

var main: Node3D
var active := false
var busy := false
var goal := Vector3.ZERO
var goal_name := ""
var route := PackedVector3Array()
var turns: Array = []             # [{at (metres from the start), kind, text}]
var metres_left := 0.0
var seconds_left := 0.0
var next_turn := {}               # {metres, kind, text}
var speak := false
var reroutes := 0

var _ids := PackedInt32Array()
var _from_start := PackedFloat32Array()
var _secs := PackedFloat32Array()
var _on := 0
var _off := 0.0
var _graph: AStar3D
var _task := -1
var _told := {}
var _voice := ""
var _serial := 0


func _ready() -> void:
	_task = WorkerThreadPool.add_task(_build)


func _build() -> void:
	var g := AStar3D.new()
	g.reserve_space(MapData.nodes.size())
	var best := PackedFloat32Array()
	best.resize(MapData.nodes.size())
	best.fill(0.0)
	for w in MapData.ways:
		var v: float = SPEED.get(w.cls, 30.0)
		for n in w.nodes:
			best[n] = maxf(best[n], v)
	for i in MapData.nodes.size():
		if best[i] > 0.0:
			g.add_point(i, MapData.nodes[i], FASTEST / best[i])
	for a in MapData.links:
		for b in MapData.links[a]:
			if g.has_point(a) and g.has_point(b):
				g.connect_points(a, b, false)
	_graph = g


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func go(p: Vector3, called := "") -> void:
	var r := MapData.nearest_road(p, 6, false, true)
	if r.is_empty():
		r = MapData.nearest_road(p, 6)
	if r.is_empty():
		main.show_message("No road near there", 2.5)
		return
	goal = r.point
	goal_name = called if called else r.name if r.name else MapData.suburb(p)
	reroutes = 0
	_find(r)


func stop() -> void:
	_serial += 1
	active = false
	busy = false
	route = PackedVector3Array()
	turns = []
	next_turn = {}
	changed.emit()


func _find(to: Dictionary) -> void:
	if busy:
		return
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	busy = true
	_serial += 1
	var serial := _serial
	var me: Vector3 = main.player().global_position
	var from := MapData.nearest_road(me, 3)
	if from.is_empty():
		from = MapData.nearest_road(me, 8)
	if from.is_empty():
		busy = false
		return
	# Set off the way the car is pointing, unless that is the wrong way along a one-way street.
	var a: int = from.b
	if not from.oneway and not main.on_foot and from.direction.dot(main.car.global_basis.z) < 0.0:
		a = from.a
	var b: int = to.a
	var start: Vector3 = from.point
	var t := WorkerThreadPool.add_task(func() -> void:
		var ids := _graph.get_id_path(a, b)
		_found.call_deferred(ids, start, serial))
	_task = t


func _found(ids: PackedInt64Array, start: Vector3, serial: int) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	busy = false
	if serial != _serial:
		return
	if ids.is_empty():
		main.show_message("No way to drive there", 3.0)
		stop()
		return
	_ids = PackedInt32Array([-1])
	route = PackedVector3Array([start])
	for i in ids:
		_ids.append(i)
		route.append(MapData.nodes[i])
	if route[-1].distance_to(goal) > 1.0:
		_ids.append(-1)
		route.append(goal)
	_from_start = PackedFloat32Array([0.0])
	_secs = PackedFloat32Array([0.0])
	for i in range(1, route.size()):
		var d := route[i].distance_to(route[i - 1])
		_from_start.append(_from_start[-1] + d)
		_secs.append(_secs[-1] + d / (_speed(i) / 3.6))
	_on = 0
	_off = 0.0
	_told = {}
	_list_turns()
	active = true
	seconds_left = _secs[-1]      # not what was left of the last trip
	changed.emit()


func _way(i: int) -> Dictionary:
	if i < 1 or i >= _ids.size() or _ids[i] < 0 or _ids[i - 1] < 0:
		return {}
	var k := MapData.edge_key(_ids[i - 1], _ids[i])
	return MapData.ways[MapData.edge_way[k]] if MapData.edge_way.has(k) else {}


func _speed(i: int) -> float:
	var w := _way(i)
	return SPEED.get(w.cls, 30.0) if w else 30.0


func _name(w: Dictionary) -> String:
	return w.get("name", "")


## Heading of the route over the metres before or after point i.
func _heading(i: int, metres: float) -> Vector2:
	var j := i
	var dir := 1 if metres > 0.0 else -1
	while j + dir >= 0 and j + dir < route.size() and absf(_from_start[j] - _from_start[i]) < absf(metres):
		j += dir
	var d := (route[j] - route[i]) * dir
	return Vector2(d.x, d.z)


func _list_turns() -> void:
	turns = []
	var street := _name(_way(1))
	for i in range(2, route.size() - 2):
		var here := _way(i)
		var next := _way(i + 1)
		if here.is_empty() or next.is_empty():
			continue
		# Somewhere else to go here?
		var others: Array = MapData.links.get(_ids[i], []).filter(func(n: int) -> bool: return n != _ids[i + 1] and n != _ids[i - 1])
		if others.is_empty():
			continue
		var a := rad_to_deg(_heading(i, -14.0).angle_to(_heading(i, 22.0)))  # right is positive: z points south
		var was := street
		if _name(next) != "":
			street = _name(next)
		var named: bool = _name(next) != "" and _name(next) != was
		var ramp: bool = str(next.cls).ends_with("_link") and not str(here.cls).ends_with("_link")
		var kind := ""
		if absf(a) > 150.0:
			kind = "u"
		elif absf(a) > 38.0:
			kind = "right" if a > 0.0 else "left"
		elif ramp:
			kind = "keep_right" if _side(i, others) > 0.0 else "keep_left"
		elif named and absf(a) > 14.0:
			kind = "slight_right" if a > 0.0 else "slight_left"
		elif named and not str(here.cls).ends_with("_link"):
			kind = "straight"
		if kind == "":
			continue
		var to := _name(next)
		for k in range(i + 1, mini(i + 14, route.size())):  # the next street name, if this piece has none
			if to != "":
				break
			to = _name(_way(k))
		var into := (" into " if kind in ["left", "right"] else " onto ") + to if to else ""
		var text: String = {left = "Turn left", right = "Turn right", u = "Make a U-turn", keep_left = "Take the ramp on the left", keep_right = "Take the ramp on the right", slight_left = "Bear left", slight_right = "Bear right", straight = "Continue"}[kind] + into
		var at := _from_start[i]
		if turns and at - turns[-1].at < 32.0:  # crossing a wide road is one turn, not two
			var both := rad_to_deg(_heading(turns[-1].i, -14.0).angle_to(_heading(i, 22.0)))
			if kind in ["left", "right"] or turns[-1].kind in ["left", "right"]:
				var k := "u" if absf(both) > 150.0 else "right" if both > 30.0 else "left" if both < -30.0 else "straight"
				turns[-1].kind = k
				turns[-1].text = {left = "Turn left", right = "Turn right", u = "Make a U-turn", straight = "Continue"}[k] + ((" into " if k in ["left", "right"] else " onto ") + to if to else "")
			continue
		turns.append({at = at, kind = kind, text = text, i = i})
	turns.append({at = _from_start[-1], kind = "arrive", text = "Arrive at " + goal_name, i = route.size() - 1})


## Which side of the other roads the route leaves on: positive is right.
func _side(i: int, others: Array) -> float:
	var mine := _heading(i, 40.0)
	var o: Vector3 = MapData.nodes[others[0]] - route[i]
	return Vector2(o.x, o.z).angle_to(mine)


func _process(delta: float) -> void:
	if not active:
		return
	var p: Vector3 = main.player().global_position
	# Where along the route are we? Look a little behind and well ahead.
	var best := INF
	var at := _on
	var along := 0.0
	for i in range(maxi(_on - 3, 0), mini(_on + 60, route.size() - 1)):
		var c := Geometry3D.get_closest_point_to_segment(p, route[i], route[i + 1])
		var d := c.distance_to(p)
		if d < best - 0.5:
			best = d
			at = i
			along = _from_start[i] + c.distance_to(route[i])
	if best < 30.0:
		_on = at
		_off = 0.0
		metres_left = _from_start[-1] - along
		seconds_left = _secs[-1] - lerpf(_secs[at], _secs[at + 1], clampf((along - _from_start[at]) / maxf(_from_start[at + 1] - _from_start[at], 0.01), 0.0, 1.0))
	else:
		_off += delta
		if _off > 1.5 and not busy:
			_off = -4.0
			reroutes += 1
			_find(MapData.nearest_road(goal, 2))
		return
	if metres_left < 18.0 or p.distance_to(goal) < 14.0:
		_say("You have arrived")
		main.show_message("You have arrived: " + goal_name, 4.0)
		stop()
		arrived.emit()
		return
	next_turn = {}
	for k in turns.size():
		var left: float = turns[k].at - along
		if left > -6.0:
			next_turn = {metres = maxf(left, 0.0), kind = turns[k].kind, text = turns[k].text, number = k}
			break
	if next_turn:
		var v: float = main.car.linear_velocity.length()
		for call in [["far", 500.0 if v > 20.0 else 220.0], ["near", clampf(v * 4.0, 35.0, 260.0)]]:
			var key := "%d%s" % [next_turn.number, call[0]]
			if next_turn.metres < call[1] and not _told.has(key):
				_told[key] = true
				if call[0] == "far":
					if next_turn.metres > call[1] * 0.6:
						_say("In %s, %s" % [spoken(next_turn.metres), next_turn.text.to_lower()])
				else:
					_say(next_turn.text)


static func metres(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if m >= 950.0 else "%d m" % (roundi(m / 50.0) * 50 if m > 200.0 else roundi(m / 10.0) * 10)


static func spoken(m: float) -> String:
	return "%.1f kilometres" % (m / 1000.0) if m >= 950.0 else "%d metres" % (roundi(m / 50.0) * 50)


func _say(text: String) -> void:
	if not speak or AudioServer.is_bus_mute(0):
		return
	if _voice == "":
		var all := DisplayServer.tts_get_voices()
		for want in ["en_AU", "en-AU", "en_GB", "en-GB", "en"]:
			for v in all:
				if _voice == "" and str(v.language).begins_with(want):
					_voice = v.id
		if _voice == "":
			speak = false
			return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, _voice, 60)
