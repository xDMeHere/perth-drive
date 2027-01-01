class_name PoliceCar
extends PerthCar
## A police car that drives itself: along the streets towards its target, then straight at it once close.

var target := Vector3.ZERO
var target_velocity := Vector3.ZERO
var chasing := false
var sees := false
var officer: Walker
var hold := false              # parked while its officer is on foot
var stuck := 0.0
var check := 5.0               # seconds to the next "am I getting anywhere" test
var was := Vector3.INF
var unseen := 0.0
var path := PackedVector3Array()
var at := 0

var _plan := 0.0
var _backing := 0.0
var _lights: Array[OmniLight3D] = []
var _beacons: Array = []
var _siren: AudioStreamPlayer3D


func _ready() -> void:
	player_controlled = false
	top_speed_kmh = 245.0
	power_kw = 430.0
	$Body.free()
	var body: Node3D = preload("res://car/police_body.glb").instantiate()
	body.name = "Body"
	add_child(body)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.82, 0.83, 0.84)
	white.roughness = 0.25
	white.clearcoat_enabled = true
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m.resource_name == "Paint":
				mi.set_surface_override_material(i, white)
			elif m.resource_name in ["LightRed", "LightBlue"]:
				var g := m.duplicate() as StandardMaterial3D
				g.emission_enabled = true
				g.emission = Color(1, 0.04, 0.03) if m.resource_name == "LightRed" else Color(0.05, 0.2, 1)
				mi.set_surface_override_material(i, g)
				_beacons.append(g)
	for k in 2:
		var l := OmniLight3D.new()
		l.position = Vector3(0.45 if k else -0.45, 1.75, -0.1)
		l.light_color = Color(0.1, 0.25, 1) if k else Color(1, 0.08, 0.05)
		l.omni_range = 16.0
		add_child(l)
		_lights.append(l)
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = load("res://sound/siren.wav")
	_siren.unit_size = 14.0
	_siren.max_distance = 420.0
	_siren.volume_db = -6.0
	_siren.bus = "Master"
	add_child(_siren)
	super()


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001 + get_instance_id() % 7 * 0.11
	for k in 2:
		var on := chasing and fposmod(t * 2.4 + k * 0.5, 1.0) < 0.5 and fposmod(t * 14.0, 1.0) < 0.7
		_lights[k].light_energy = 5.0 if on else 0.0
		if k < _beacons.size():
			_beacons[k].emission_energy_multiplier = 9.0 if on else 0.0
	var sound := chasing and not hold and is_inside_tree()
	if sound != _siren.playing:
		_siren.playing = sound


## Shortest way along the streets (one-way rules ignored, as in a real pursuit).
func _route() -> void:
	var from := MapData.nearest_road(global_position, 2)
	var to := MapData.nearest_road(target, 2)
	path = PackedVector3Array()
	at = 0
	if from.is_empty() or to.is_empty():
		return
	var start: int = from.b if from.direction.dot(global_basis.z) > 0.0 else from.a
	var nodes := MapData.nodes
	var goal: int = to.a
	var cost := {start: 0.0}
	var came := {}
	var heap := [[0.0, start]]
	var best := start
	var best_h := INF
	for i in 1400:
		if heap.is_empty():
			break
		var c: int = _pop(heap)[1]
		var h := nodes[c].distance_to(target)
		if h < best_h:
			best_h = h
			best = c
		if c == goal or c == to.b:
			best = c
			break
		for n in MapData.links.get(c, []):
			var g: float = cost[c] + nodes[c].distance_to(nodes[n])
			if g < cost.get(n, INF):
				cost[n] = g
				came[n] = c
				_push(heap, [g + nodes[n].distance_to(target), n])
	var list := [nodes[best]]
	while came.has(best):
		best = came[best]
		list.append(nodes[best])
	list.reverse()
	for i in list.size():
		# Keep left of the middle.
		var d: Vector3 = (list[mini(i + 1, list.size() - 1)] - list[maxi(i - 1, 0)])
		path.append(list[i] + Vector3(d.z, 0, -d.x).normalized() * 1.5)


func way_to_go() -> float:
	_route()
	var s := 0.0
	for i in path.size() - 1:
		s += path[i].distance_to(path[i + 1])
	return s


func _push(h: Array, v: Array) -> void:
	h.append(v)
	var i := h.size() - 1
	while i > 0 and h[(i - 1) / 2][0] > h[i][0]:
		var p := (i - 1) / 2
		var t: Array = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h:
		h[0] = last
		var i := 0
		while true:
			var c := i * 2 + 1
			if c >= h.size():
				break
			if c + 1 < h.size() and h[c + 1][0] < h[c][0]:
				c += 1
			if h[i][0] <= h[c][0]:
				break
			var t: Array = h[c]
			h[c] = h[i]
			h[i] = t
			i = c
	return top


func _physics_process(delta: float) -> void:
	_drive(delta)
	super(delta)


func _drive(delta: float) -> void:
	handbrake = false
	if hold or not chasing:
		throttle = clampf(-speed() * 0.5, -1.0, 1.0) if absf(speed()) > 1.0 else 0.0
		handbrake = absf(speed()) < 1.0
		steer = 0.0
		stuck = 0.0
		return
	var pos := global_position
	var gap := pos.distance_to(target)
	_plan -= delta
	if _plan <= 0.0:
		_plan = 0.7 if gap < 120.0 else 1.6
		if not (sees and gap < 45.0):
			_route()
	var aim := target + target_velocity * clampf(gap / 40.0, 0.0, 0.8)
	var limit := 245.0
	if not (sees and gap < 45.0) and path.size() > 1:
		while at < path.size() - 1 and (path[at] - pos).dot(global_basis.z) < 2.0 and pos.distance_to(path[at]) < 30.0:
			at += 1
		var reach := 6.0 + absf(speed()) * 0.62
		var i := at
		var run := pos.distance_to(path[i])
		while i < path.size() - 1 and run < reach:
			run += path[i].distance_to(path[i + 1])
			i += 1
		aim = path[i]
		# Slow for the bends ahead.
		var s := pos.distance_to(path[at])
		for k in range(at, mini(at + 26, path.size() - 2)):
			if s > 150.0:
				break
			var a := path[maxi(k - 1, 0)]
			var u := Vector2(path[k].x - a.x, path[k].z - a.z)
			var w := Vector2(path[k + 1].x - path[k].x, path[k + 1].z - path[k].z)
			if u.length() > 0.5 and w.length() > 0.5:
				var bend := absf(u.angle_to(w))
				if bend > 0.08:
					var r := maxf(7.0, minf(u.length(), w.length()) / bend)
					limit = minf(limit, sqrt(8.5 * r + 2.0 * 7.5 * maxf(s - 4.0, 0.0)) * 3.6)
			s += path[k].distance_to(path[k + 1])
	else:
		# Close in, but pull up beside a stopped car instead of ramming it.
		var calm := target_velocity.length() < 4.0
		limit = (target_velocity.length() + clampf((gap - 7.0) * 0.7, -4.0, 25.0)) * 3.6 if not calm else limit
	if sees and target_velocity.length() < 4.0:
		limit = minf(limit, sqrt(maxf(gap - 8.0, 0.0) * 11.0) * 3.6)
	var local := global_transform.affine_inverse() * aim
	steer = clampf(-atan2(local.x, maxf(local.z, 0.5)) * 2.4, -1.0, 1.0)
	if local.z < 0.0:
		steer = -signf(local.x)
		limit = minf(limit, 30.0)
	var v := speed() * 3.6
	throttle = clampf((limit - v) * 0.12, -1.0, 1.0)
	if limit < 4.0 and absf(v) < 4.0:
		throttle = 0.0
	stuck = stuck + delta if absf(v) < 4.0 and limit > 12.0 else maxf(stuck - delta * 2.0, 0.0)
	if stuck > 1.3 and _backing <= 0.0:
		_backing = 1.5
		stuck = 0.0
	if _backing > 0.0:
		_backing -= delta
		throttle = -1.0
		steer = -steer
