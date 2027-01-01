class_name Traffic
extends Node3D
## Cars that follow the real streets around the player. They keep left, obey one-way streets, slow for bends,
## queue behind each other and the player, and take turns at junctions. Cars far away are moved closer, out of sight.

@export var car_count := 70
@export var nearest_spawn := 90.0
@export var farthest_spawn := 380.0
@export var remove_beyond := 460.0

const CAR_HALF := 2.15
const STOP_LINE := 8.5     # stop this far before the middle of a junction
const JUNCTION_SIZE := 16.0
const LIMITS := {motorway = 80.0, trunk = 65.0, primary = 52.0, secondary = 50.0, tertiary = 45.0, unclassified = 42.0, residential = 38.0}
const PAINTS := [Color(0.72, 0.73, 0.74), Color(0.72, 0.73, 0.74), Color(0.33, 0.35, 0.37), Color(0.03, 0.03, 0.035), Color(0.05, 0.11, 0.28), Color(0.3, 0.03, 0.03), Color(0.1, 0.2, 0.14), Color(0.42, 0.36, 0.26)]

var player: PerthCar
var focus: Node3D                     # cars are kept around this; the player's car if not set
## Other real cars (police) and people on the road, refreshed by the game.
var others: Array = []
var people: Array = []
var company: Array[Node3D] = []      # every player sharing this traffic; empty when alone
var signals: Signals                  # traffic lights, if there are any
var enabled := true
var night := false
var cars: Array[TrafficCar] = []
var junction := PackedInt32Array()   # road node -> junction number, or -1
var routes: Dictionary = {}          # edge -> nodes you can go on to without ever reaching a dead end
var stats := {spawned = 0, recycled = 0, think_usec = 0, move_usec = 0, blocked_roads = {}}

var _back: Dictionary = {}           # edge -> nodes that lead into it
var _oneways: Dictionary = {}        # 10 m cell -> one-way road pieces
var _least: Dictionary = {}
var _edges: Array = []               # [from, to, weight]
var _edge_cells: Dictionary = {}
var _holders: Dictionary = {}        # junction -> cars crossing it
var _queues: Dictionary = {}         # junction -> cars waiting for it
var _cells: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _tick := 0
var _fill := 0
var _tail_mats: Array[StandardMaterial3D] = []
var _head_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	_rng.randomize()
	if MapData.extra.has("routes"):
		routes = MapData.extra.routes
		junction = MapData.extra.junction
		_oneways = MapData.extra.oneways
		_edges = MapData.extra.edges
		_edge_cells = MapData.extra.edge_cells
	else:
		_find_routes()
		_find_junctions()
	for e in [0.0, 1.0, 4.0]:
		_tail_mats.append(_lamp(Color(0.35, 0.01, 0.01), Color(1, 0.03, 0.02), e))
	for e in [0.0, 5.0]:
		_head_mats.append(_lamp(Color(0.85, 0.88, 0.9), Color(1, 0.96, 0.88), e))
	refill()


func _lamp(c: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.15
	m.emission_enabled = energy > 0.0
	m.emission = glow
	m.emission_energy_multiplier = energy
	return m


func seed_with(n: int) -> void:
	_rng.seed = n


# ---------------------------------------------------------------- the road network

func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _find_routes() -> void:
	var nodes := MapData.nodes
	for a in MapData.links:
		for b in MapData.links[a]:
			if _way(a, b).cls == "service":
				continue
			var out := []
			var d := _flat(nodes[b] - nodes[a])
			for c in MapData.links.get(b, []):
				if c != a and _way(b, c).cls != "service" and absf(d.angle_to(_flat(nodes[c] - nodes[b]))) < deg_to_rad(112):
					out.append(c)
					var k2 := MapData.edge_key(b, c)
					if not _back.has(k2):
						_back[k2] = []
					_back[k2].append(a)
			routes[MapData.edge_key(a, b)] = out
	for k in MapData.edge_way:
		if MapData.ways[MapData.edge_way[k]].oneway:
			var n: Vector3 = nodes[MapData.key_from(k)]
			_oneways.get_or_add(Vector2i(floori(n.x / 10.0), floori(n.z / 10.0)), []).append([MapData.key_from(k), MapData.key_to(k)])
	var dead := []
	for k in routes:
		if routes[k].is_empty():
			dead.append(k)
	_prune(dead)


## Remove these roads, and then any road that now only leads to a dead end or off the map.
func _prune(dead: Array) -> void:
	while dead:
		var k: int = dead.pop_back()
		if not routes.has(k):
			continue
		routes.erase(k)
		var b := MapData.key_from(k)
		var c := MapData.key_to(k)
		for a in _back.get(k, []):
			var ka := MapData.edge_key(a, b)
			if routes.has(ka):
				routes[ka].erase(c)
				if routes[ka].is_empty():
					dead.append(ka)


## Needs the physics world, so it runs on the first tick: drop lanes that a building, wall or tree sticks into.
func _prepare() -> void:
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 2
	var dead := []
	for k in routes:
		var a := MapData.nodes[MapData.key_from(k)]
		var b := MapData.nodes[MapData.key_to(k)]
		var d := b - a
		if d.length() < 0.5:
			continue
		var w := _way(MapData.key_from(k), MapData.key_to(k))
		box.size = Vector3(1.7, 0.6, d.length())
		var left := _left(MapData.key_from(k), MapData.key_to(k))
		for lane in [0.0, 0.5, 1.0]:
			var at := (a + b) * 0.5 + left * _lane_at(MapData.key_from(k), MapData.key_to(k), lane) + Vector3.UP * 1.1
			q.transform = Transform3D(Basis.looking_at(-d.normalized()), at)
			if space.intersect_shape(q, 1):
				dead.append(k)
				stats.blocked_roads.get_or_add(w.name, 0)
				stats.blocked_roads[w.name] += 1
				break
	_prune(dead)
	var nodes := MapData.nodes
	for k in routes:
		var a: int = MapData.key_from(k)
		var b: int = MapData.key_to(k)
		var m := (nodes[a] + nodes[b]) * 0.5
		var cell := Vector2i(floori(m.x / 50.0), floori(m.z / 50.0))
		if not _edge_cells.has(cell):
			_edge_cells[cell] = []
		_edge_cells[cell].append(_edges.size())
		_edges.append([a, b])


func _find_junctions() -> void:
	var near := {}
	for k in MapData.edge_way:
		if MapData.ways[MapData.edge_way[k]].cls == "service":
			continue
		var a: int = MapData.key_from(k)
		var b: int = MapData.key_to(k)
		for p in [[a, b], [b, a]]:
			if not near.has(p[0]):
				near[p[0]] = {}
			near[p[0]][p[1]] = true
	junction.resize(MapData.nodes.size())
	junction.fill(-1)
	var count := 0
	for n in near:
		if near[n].size() < 3 or junction[n] >= 0:
			continue
		# Gather the junction nodes close by (dual carriageways cross in several places) and the road between them.
		var dist := {n: 0.0}
		var from := {}
		var todo := [n]
		junction[n] = count
		while todo:
			var a: int = todo.pop_front()
			for b in near[a]:
				var d: float = dist[a] + MapData.nodes[a].distance_to(MapData.nodes[b])
				if d < JUNCTION_SIZE and d < dist.get(b, INF):
					dist[b] = d
					from[b] = a
					todo.append(b)
					if near[b].size() > 2 and junction[b] < 0:
						var c: int = b
						while c != n and junction[c] < 0:
							junction[c] = count
							c = from[c]
		count += 1


func _way(a: int, b: int) -> Dictionary:
	return MapData.ways[MapData.edge_way[MapData.edge_key(a, b)]]


## How far left of the road's centre line this car drives.
func _offset(w: Dictionary, lane: float) -> float:
	var half: float = w.width * 0.5
	var n := int(w.lanes)
	if w.oneway:
		if n < 2:
			return 0.0
		var l := roundf(lane * (n - 1))
		return half - 0.4 - (w.width - 0.8) / n * (l + 0.5)
	var side := maxi(n / 2, 1)
	var l2 := roundf(lane * (side - 1))
	return half - 0.4 - (half - 0.4) / side * (l2 + 0.5)


## Lane position on the road from a to b. Where two one-way halves of a street run close together or join,
## keep to our own half.
func _lane_at(a: int, b: int, lane: float) -> float:
	var w := _way(a, b)
	var o := _offset(w, lane)
	if not w.oneway or o > 1.2:
		return o
	var key := MapData.edge_key(a, b)
	if not _least.has(key):
		var least := -INF
		var d := (MapData.nodes[b] - MapData.nodes[a]).normalized()
		var right := -_left(a, b)
		for p in [MapData.nodes[a], MapData.nodes[b]]:
			var cell := Vector2i(floori(p.x / 10.0), floori(p.z / 10.0))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for e in _oneways.get(cell + Vector2i(dx, dz), []):
						var q := MapData.nodes[e[0]]
						var f := (MapData.nodes[e[1]] - q).normalized()
						var gap := (q - p as Vector3).dot(right)
						if f.dot(d) < -0.7 and gap > -1.0 and absf((q - p as Vector3).dot(d)) < 5.0 and absf(q.y - p.y) < 3.0:
							least = maxf(least, 1.2 - gap * 0.5)
		_least[key] = least
	return minf(maxf(o, _least[key]), maxf(w.width * 0.5 - 1.1, o))


func _left(a: int, b: int) -> Vector3:
	var d := MapData.nodes[b] - MapData.nodes[a]
	return Vector3(d.z, 0, -d.x).normalized()


func _extend(c: TrafficCar) -> void:
	var ahead := 0.0
	for i in range(c.at, c.pts.size() - 1):
		ahead += c.pts[i].distance_to(c.pts[i + 1])
	while ahead < 110.0:
		var n := c.ids.size()
		var a := c.ids[n - 2]
		var b := c.ids[n - 1]
		var options: Array = routes[MapData.edge_key(a, b)]
		var next: int = options[0]
		if options.size() > 1:
			next = _choose(c, a, b, options)
		# The lane point at b sits between the road before and the road after it.
		var l1 := _left(a, b)
		var l2 := _left(b, next)
		var o1 := _lane_at(a, b, c.lane)
		var o2 := _lane_at(b, next, c.lane)
		var o := (o1 + o2) * 0.5
		if _way(a, b).oneway != _way(b, next).oneway:
			o = o2 if _way(a, b).oneway else o1
		var mid := l1 + l2
		var q := MapData.nodes[b]
		if mid.length() > 0.3:
			mid = mid.normalized()
			q += mid * o / maxf(mid.dot(l1), 0.7)
		c.pts[n - 1] = q
		c.ids.append(next)
		c.pts.append(MapData.nodes[next] + l2 * o2)
		ahead += MapData.nodes[b].distance_to(MapData.nodes[next])


func _choose(c: TrafficCar, a: int, b: int, options: Array) -> int:
	var d := _flat(MapData.nodes[b] - MapData.nodes[a])
	var total := 0.0
	var weights := []
	var from := _way(a, b)
	var many: bool = int(from.lanes) > (1 if from.oneway else 2)
	for o in options:
		var turn := rad_to_deg(d.angle_to(_flat(MapData.nodes[o] - MapData.nodes[b])))  # + is right
		var w := 3.0 if absf(turn) < 25.0 else 1.0
		# Turn only from the lane on that side.
		if many and turn > 35.0 and c.lane < 0.99:
			w = 0.01
		elif many and turn < -35.0 and c.lane > 0.01:
			w = 0.01
		weights.append(w)
		total += w
	var r := _rng.randf() * total
	for i in options.size():
		r -= weights[i]
		if r <= 0.0:
			return options[i]
	return options[-1]


# ---------------------------------------------------------------- adding and removing cars

func set_enabled(on: bool) -> void:
	enabled = on
	if on:
		refill()
	else:
		for c in cars.duplicate():
			_remove(c)


## Call after moving the player somewhere new: fills the streets at once.
func refill() -> void:
	_fill = 20
	if player:
		clear_around(_centre(), 30.0)


func _centre() -> Vector3:
	return (focus if focus else player).global_position


static func velocity_of(o: Node3D) -> Vector3:
	return o.velocity() if o is TrafficCar else o.linear_velocity


## Distance to the nearest player sharing this traffic.
func _closest(p: Vector3) -> float:
	var d := p.distance_to(_centre())
	for n in company:
		if is_instance_valid(n):
			d = minf(d, p.distance_to(n.global_position))
	return d


func tail_material() -> Material:
	return _tail_mats[int(night)]


func head_material() -> Material:
	return _head_mats[int(night)]


func clear_around(p: Vector3, radius: float) -> void:
	for c in cars.duplicate():
		if c.global_position.distance_to(p) < radius:
			_remove(c)


func _remove(c: TrafficCar) -> void:
	_forget(c)
	cars.erase(c)
	c.queue_free()
	stats.recycled += 1


func _forget(c: TrafficCar) -> void:
	for j in c.held:
		if _holders.has(j):
			_holders[j].erase(c)
	c.held.clear()
	if c.wait_for >= 0 and _queues.has(c.wait_for):
		_queues[c.wait_for].erase(c)
	c.wait_for = -1


func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3.UP)


func _spawn() -> void:
	var closest := 35.0 if _fill > 0 else nearest_spawn
	var middle := company[_rng.randi() % company.size()].global_position if company else _centre()
	for attempt in 12:
		var ang := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(closest * closest, farthest_spawn * farthest_spawn))
		var p := middle + Vector3(cos(ang) * r, 0, sin(ang) * r)
		var list: Array = _edge_cells.get(Vector2i(floori(p.x / 50.0), floori(p.z / 50.0)), [])
		if list.is_empty():
			continue
		var e: Array = _edges[list[_rng.randi() % list.size()]]
		var w := _way(e[0], e[1])
		# Quiet streets get fewer cars than main roads.
		if w.cls in ["residential", "unclassified"] and _rng.randf() < 0.55:
			continue
		if junction[e[0]] >= 0 or junction[e[1]] >= 0 or MapData.nodes[e[0]].distance_to(MapData.nodes[e[1]]) < 1.0:
			continue
		var lane := float(_rng.randi() % 2) if int(w.lanes) < 3 else _rng.randi() % 3 * 0.5
		var left := _left(e[0], e[1]) * _lane_at(e[0], e[1], lane)
		var at := MapData.nodes[e[0]] + left
		if _fill <= 0 and (at.distance_to(_centre()) < 260.0 and _seen(at) or company.size() > 1 and _closest(at) < 130.0):
			continue
		var clear := at.distance_to(player.global_position) > 25.0 and _closest(at) > 20.0
		for c in cars:
			if c.global_position.distance_squared_to(at) < 196.0:
				clear = false
				break
		if not clear:
			continue
		var van := _rng.randf() < 0.18
		var c := TrafficCar.new()
		var paint := StandardMaterial3D.new()
		var hue := 0 if van and _rng.randf() < 0.7 else _rng.randi() % PAINTS.size()
		paint.albedo_color = PAINTS[hue]
		paint.roughness = 0.3
		paint.metallic = 0.35
		var patrol := not van and cars.size() > 6 and patrols() < 2 and _rng.randf() < 0.12
		c.patrol = patrol
		if patrol:
			paint.albedo_color = Color(0.82, 0.83, 0.84)
			paint.metallic = 0.0
		paint.clearcoat_enabled = true
		var kind := 2 if van else 3 if patrol else 5 if _rng.randf() < 0.2 else int(_rng.randf() < 0.5)
		c.look = kind * 10 + hue
		c.setup([preload("res://car/car_body.glb"), preload("res://car/sedan_body.glb"), preload("res://car/van_body.glb"), preload("res://car/police_body.glb"), preload("res://car/sport_body.glb"), preload("res://car/ute_body.glb")][kind], preload("res://car/car_wheel.glb"), paint, 2.0 if van else 1.45)
		c.ids = PackedInt32Array([e[0], e[1]])
		c.pts = PackedVector3Array([at, MapData.nodes[e[1]] + left])
		c.lane = lane
		c.cruise = _rng.randf_range(0.86, 1.06)
		c.phase = _rng.randi() % 6
		c.yaw = atan2(c.pts[1].x - at.x, c.pts[1].z - at.z)
		_extend(c)
		c.speed = _limit(c) * 0.7
		add_child(c)
		c.global_transform = Transform3D(Basis(Vector3.UP, c.yaw), at)
		c.reset_physics_interpolation()
		c.set_tail(_tail_mats[int(night)])
		c.set_head(_head_mats[int(night)])
		cars.append(c)
		stats.spawned += 1
		return


func patrols() -> int:
	var n := 0
	for c in cars:
		n += int(c.patrol)
	return n


func set_night(on: bool) -> void:
	night = on
	for c in cars:
		c.set_head(_head_mats[int(on)])
		c.set_tail(_tail_mats[2 if c.braking else int(on)])


# ---------------------------------------------------------------- driving

func _physics_process(delta: float) -> void:
	if player == null or not enabled:
		return
	_tick += 1
	if _fill > 0:
		for i in 6:
			if cars.size() < car_count:
				_spawn()
		_fill -= 1
	elif cars.size() < car_count and _tick % 4 == 0:
		_spawn()
	var t := Time.get_ticks_usec()
	_cells.clear()
	for c in cars:
		var k := _cell(c.global_position)
		if not _cells.has(k):
			_cells[k] = []
		_cells[k].append(c)
	for c in cars:
		if (_tick + c.phase) % 6 == 0 and not c.loose:
			_think(c, delta * 6.0)
	var t2 := Time.get_ticks_usec()
	stats.think_usec += t2 - t
	var gone := []
	for c in cars:
		if c.loose:
			c.loose_time += delta
		else:
			_near_miss(c, player, delta)
			for o in others:
				if not c.loose:
					_near_miss(c, o, delta)
		if not c.loose:
			_move(c, delta)
		var d := _closest(c.global_position)
		var tired := c.loose_time > 12.0 or c.still > 25.0
		if d > remove_beyond or c.global_position.y < -3.0 or (tired and d > 40.0 and not _seen(c.global_position)) or c.still > 90.0 and d > 120.0:
			gone.append(c)
	for c in gone:
		_remove(c)
	stats.move_usec += Time.get_ticks_usec() - t2


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 40.0), floori(p.z / 40.0))


func _limit(c: TrafficCar) -> float:
	var i := mini(c.at, c.ids.size() - 2)
	var w := _way(c.ids[i], c.ids[i + 1])
	var limit: float = w.get("limit", 0)
	return (limit * 0.96 if limit > 20.0 else LIMITS.get(w.cls, 40.0)) / 3.6 * c.cruise


## Intelligent Driver Model: how hard to brake for something `gap` metres ahead doing `v2`.
func _idm(v: float, v2: float, gap: float, keep: float) -> float:
	var want := keep + maxf(0.0, v * 1.1 + v * (v - v2) / (2.0 * sqrt(1.8 * 3.0)))
	return 1.8 * pow(want / maxf(gap, 0.3), 2.0)


## Ten times a second: look ahead and decide how hard to accelerate or brake.
func _think(c: TrafficCar, dt: float) -> void:
	_extend(c)
	if c.at > 40:
		c.pts = c.pts.slice(c.at - 20)
		c.ids = c.ids.slice(c.at - 20)
		c.at = 20
	var v := c.speed
	var pos := c.global_position
	var goal := _limit(c)
	var reach := 12.0 + v * 3.2
	var line := PackedVector3Array([pos])
	var along := PackedFloat32Array([0.0])
	var s := 0.0
	var prev := pos
	var stop_at := INF
	var i := c.at + 1
	while i < c.pts.size() and s < reach:
		var q := c.pts[i]
		var l := prev.distance_to(q)
		var n := maxi(1, ceili(l / 2.2))
		for k in range(1, n + 1):
			line.append(prev.lerp(q, float(k) / n))
			along.append(s + l * k / n)
		s += l
		if i + 1 < c.pts.size():
			var out := c.pts[i + 1] - q
			var bend := absf(_flat(q - c.pts[i - 1]).angle_to(_flat(out)))
			if bend > 0.06:
				var radius := maxf(5.5, minf(q.distance_to(c.pts[i - 1]), out.length()) / bend)
				goal = minf(goal, sqrt(2.6 * radius + 2.0 * 2.0 * maxf(s - 4.0, 0.0)))
		var j := junction[c.ids[i]]
		if j >= 0 and not c.held.has(j) and stop_at == INF:
			if not _may_enter(c, j, i, s, dt):
				stop_at = maxf(s - STOP_LINE, 0.0)
		prev = q
		i += 1
	if stop_at == INF and c.wait_for >= 0:
		_queues[c.wait_for].erase(c)
		c.wait_for = -1
		c.waiting = 0.0
	# Anything in the way?
	var brake := 0.0
	c.blocker = null
	var cell := _cell(pos)
	var ahead := 1 + int(reach > 40.0)
	for dx in range(-ahead, ahead + 1):
		for dz in range(-ahead, ahead + 1):
			for o in _cells.get(cell + Vector2i(dx, dz), []):
				if o == c or o.global_position.distance_squared_to(pos) > (reach + 4.0) * (reach + 4.0):
					continue
				if o.blocker == c and c.still > 4.0 and not o.loose and o.get_instance_id() > c.get_instance_id():
					continue  # stuck nose to nose: this one squeezes past
				var gap := _gap(line, along, o.global_position, o.global_basis.z)
				if gap < INF:
					var b := _idm(v, maxf(0.0, o.velocity().dot(c.global_basis.z)), gap, 2.2)
					if b > brake:
						brake = b
						c.blocker = o
	if player.global_position.distance_to(pos) < reach + 4.0:
		var gap := _gap(line, along, player.global_position, player.global_basis.z)
		if gap < INF:
			brake = maxf(brake, _idm(v, maxf(0.0, player.linear_velocity.dot(c.global_basis.z)), gap, 2.8))
	for o in others:
		if o.global_position.distance_to(pos) < reach + 4.0:
			var gap := _gap(line, along, o.global_position, o.global_basis.z)
			if gap < INF:
				brake = maxf(brake, _idm(v, maxf(0.0, velocity_of(o).dot(c.global_basis.z)), gap, 2.8))
	for p: Vector3 in people:
		if p.distance_to(pos) < reach:
			for k in line.size():
				if Vector2(line[k].x - p.x, line[k].z - p.z).length() < 1.7 and absf(line[k].y - p.y) < 2.5:
					brake = maxf(brake, _idm(v, 0.0, maxf(along[k] - CAR_HALF, 0.05), 2.5))
					break
	if stop_at < INF:
		brake = maxf(brake, _idm(v, 0.0, stop_at, 0.4))
	c.accel = clampf(1.8 * (1.0 - pow(v / maxf(goal, 0.5), 4.0)) - brake, -8.0, 1.8)
	if v < 0.15 and c.accel < 0.2:
		c.accel = -2.0
	c.still = c.still + dt if v < 0.2 else 0.0
	_release(c)
	var braking := c.accel < -0.8
	if braking != c.braking:
		c.braking = braking
		c.set_tail(_tail_mats[2 if braking else int(night)])


## Free distance along the route before touching a car at p that points along f, or INF.
func _gap(line: PackedVector3Array, along: PackedFloat32Array, p: Vector3, f: Vector3) -> float:
	for k in line.size():
		var q := line[k]
		if absf(q.y - p.y) > 3.0:
			continue
		var d := Vector2(q.x - p.x, q.z - p.z)
		var x := absf(d.x * f.z - d.y * f.x)
		var z := absf(d.x * f.x + d.y * f.z)
		if x < 1.75 and z < 2.9:
			if k == 0:
				# Overlapping already: only matters if it is in front.
				var fwd := line[mini(1, line.size() - 1)] - q
				if d.dot(Vector2(fwd.x, fwd.z)) > 0.0:
					return INF
			return maxf(along[k] - CAR_HALF, 0.05)
	return INF


# ---------------------------------------------------------------- junctions

## The car's route through junction j, entered at route point i.
func _route(c: TrafficCar, j: int, i: int) -> PackedVector3Array:
	var last := i
	while last + 1 < c.ids.size() and junction[c.ids[last + 1]] == j:
		last += 1
	var out := PackedVector3Array()
	var from := maxi(i - 1, 0)
	out.append(c.pts[i].move_toward(c.pts[from], 6.0))
	for k in range(i, last + 1):
		if k > i:
			var n := ceili(c.pts[k - 1].distance_to(c.pts[k]) / 2.0)
			for m in range(1, n):
				out.append(c.pts[k - 1].lerp(c.pts[k], float(m) / n))
		out.append(c.pts[k])
	var left := 11.0
	while left > 0.0 and last + 1 < c.pts.size():
		var l := c.pts[last].distance_to(c.pts[last + 1])
		var go := minf(l, left)
		var steps := maxi(1, ceili(go / 2.0))
		for m in range(1, steps + 1):
			out.append(c.pts[last].move_toward(c.pts[last + 1], go * m / steps))
		left -= l
		last += 1
	return out


func _clash(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a[0].distance_squared_to(b[0]) < 2.25 and a[1].distance_squared_to(b[1]) < 2.25:
		return false  # one behind the other
	for p in a:
		for q in b:
			if p.distance_squared_to(q) < 6.5:
				return true
	return false


func _may_enter(c: TrafficCar, j: int, i: int, s: float, dt: float) -> bool:
	# Too far away to ask yet: no need to slow down either.
	var need := c.speed * c.speed / 5.0 + STOP_LINE + 6.0
	if s > need:
		return true
	if signals and s > STOP_LINE - 2.0:
		var light := signals.state(j, (c.pts[i] - c.pts[maxi(i - 1, 0)]).normalized())
		if light == Signals.RED or light == Signals.AMBER and s - STOP_LINE > c.speed * c.speed / 7.0:
			if c.wait_for >= 0:
				_queues[c.wait_for].erase(c)
				c.wait_for = -1
			c.waiting = 0.0
			c.still = minf(c.still, 3.0)
			return false
	var route := _route(c, j, i)
	var others: Array = _holders.get(j, [])
	var ok := true
	if s > 3.0:  # closer than that it is already in the junction
		for o in others:
			if _clash(route, o.held[j]):
				ok = false
				break
		if ok:
			for o in _queues.get(j, []):
				if o != c and o.waiting > 5.0 and o.waiting > c.waiting and o.held.is_empty() and _clash(route, _route(o, j, _entry(o, j))):
					ok = false
					break
		if ok:
			# Somebody waiting to cross is standing in our way: let them go first.
			for o in _queues.get(j, []):
				if o != c and _in_way(route, o) and not (_in_way(_route(o, j, _entry(o, j)), c) and o.get_instance_id() > c.get_instance_id()):
					ok = false
					break
		if ok and _exit_blocked(c, route):
			ok = false
		if c.waiting > 20.0 and not _occupied(c, route):
			ok = true
	if ok:
		if not _holders.has(j):
			_holders[j] = []
		_holders[j].append(c)
		c.held[j] = route
		return true
	if c.wait_for != j:
		if c.wait_for >= 0:
			_queues[c.wait_for].erase(c)
		c.wait_for = j
		c.waiting = 0.0
		if not _queues.has(j):
			_queues[j] = []
		_queues[j].append(c)
	if c.speed < 2.0:
		c.waiting += dt
	return false


func _in_way(route: PackedVector3Array, o: TrafficCar) -> bool:
	var f := o.global_basis.z
	for q in route:
		var d := q - o.global_position
		if absf(d.y) < 3.0 and absf(d.x * f.z - d.z * f.x) < 1.85 and absf(d.x * f.x + d.z * f.z) < 2.9:
			return true
	return false


func _entry(c: TrafficCar, j: int) -> int:
	for i in range(c.at, c.ids.size()):
		if junction[c.ids[i]] == j:
			return i
	return mini(c.at + 1, c.ids.size() - 1)


## Don't drive into a junction unless there is room to leave it.
func _exit_blocked(c: TrafficCar, route: PackedVector3Array) -> bool:
	var end := route[route.size() - 1]
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o in _cells.get(_cell(end) + Vector2i(dx, dz), []):
				if o != c and o.speed < 1.0 and o.global_position.distance_squared_to(end) < 16.0:
					return true
	return player.linear_velocity.length() < 1.0 and player.global_position.distance_squared_to(end) < 16.0


func _occupied(c: TrafficCar, route: PackedVector3Array) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o in _cells.get(_cell(route[0]) + Vector2i(dx, dz), []):
				if o == c:
					continue
				for p in route:
					if o.global_position.distance_squared_to(p) < 9.0:
						return true
	return false


func _release(c: TrafficCar) -> void:
	for j in c.held.keys():
		var route: PackedVector3Array = c.held[j]
		var n := route.size()
		# Done once the back bumper is clear of the junction.
		var done := (c.global_position - route[n - 1]).dot(route[n - 1] - route[n - 2]) > -3.0 and c.global_position.distance_to(route[n - 1]) < 14.0
		if done or c.global_position.distance_to(route[0]) > 75.0:
			c.held.erase(j)
			_holders[j].erase(c)


# ---------------------------------------------------------------- moving

## Cars run along their lane like a tram on rails, with the corners rounded off by averaging the lane
## over a few metres around each end of the car. That way they can never lose the lane.
func _move(c: TrafficCar, delta: float) -> void:
	c.speed = maxf(0.0, c.speed + c.accel * delta)
	if c.speed < 0.02:
		c.turn_wheels(0.0, 0.0)
		return
	c.along += c.speed * delta
	while c.at < c.pts.size() - 3:
		var l := c.pts[c.at].distance_to(c.pts[c.at + 1])
		if c.along < l:
			break
		c.along -= l
		c.at += 1
	var back := Vector3.ZERO
	var front := Vector3.ZERO
	var i := c.at
	var base := 0.0  # distance from pts[at] to pts[i]
	while i > 0 and base > c.along - 5.4:
		i -= 1
		base -= c.pts[i].distance_to(c.pts[i + 1])
	for k in 7:
		var s := c.along + (k - 3) * 1.8
		while i < c.pts.size() - 2 and base + c.pts[i].distance_to(c.pts[i + 1]) < s:
			base += c.pts[i].distance_to(c.pts[i + 1])
			i += 1
		var q := c.pts[i].move_toward(c.pts[i + 1], maxf(s - base, 0.0))
		if k < 5:
			back += q * 0.2
		if k > 1:
			front += q * 0.2
	var p := (front + back) * 0.5
	var road_y := p.y
	var was := c.yaw
	if _flat(front).distance_to(_flat(back)) > 0.5:
		c.yaw = lerp_angle(c.yaw, atan2(front.x - back.x, front.z - back.z), 1.0 - exp(-14.0 * delta))
	var bend := clampf(angle_difference(was, c.yaw) / maxf(c.speed * delta, 0.01), -0.25, 0.25)
	c.steer = lerpf(c.steer, atan(2.66 * bend), 1.0 - exp(-8.0 * delta))
	var f := Vector3(sin(c.yaw), 0, cos(c.yaw))
	# Sit on the road: one ray under the nose, one under each rear wheel.
	var r := Vector3(f.z, 0, -f.x)
	var nose := _ground(p + f * 1.33, road_y)
	var rl := _ground(p - f * 1.33 + r * 0.75, road_y)
	var rr := _ground(p - f * 1.33 - r * 0.75, road_y)
	var up := (rr - rl).cross(nose - rl).normalized()
	if up.y < 0.0:
		up = -up
	up = c.global_basis.y.lerp(up, 1.0 - exp(-12.0 * delta)).normalized()
	var y := (nose.y + (rl.y + rr.y) * 0.5) * 0.5
	p.y = lerpf(c.global_position.y, y, 1.0 - exp(-18.0 * delta)) if absf(y - c.global_position.y) < 1.0 else y
	var x := up.cross(f).normalized()
	c.global_transform = Transform3D(Basis(x, up, x.cross(up)), p)
	c.turn_wheels(delta, c.steer)


func _ground(p: Vector3, road_y: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, road_y + 1.6, p.z), Vector3(p.x, road_y - 3.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else Vector3(p.x, road_y, p.z)


## Let go of a car just before the player hits it, so that both of them feel the knock.
func _near_miss(c: TrafficCar, player: Node3D, delta: float) -> void:
	var rel := velocity_of(player) - c.global_basis.z * c.speed
	var d := player.global_position - c.global_position
	if d.length_squared() > 49.0 or rel.length() < 1.5 or rel.dot(d) > 0.0:
		return
	for step in 4:  # where will the player be, compared with this car, over the next few moments?
		var t := player.global_transform.translated(rel * delta * step)
		if _touch(c.global_transform, t, 0.05) or _touch(t, c.global_transform, 0.05):
			_forget(c)
			c.knock()
			return


func _touch(a: Transform3D, b: Transform3D, margin: float) -> bool:
	var inv := a.affine_inverse()
	for q in [Vector3(0.86, 0.6, 2.13), Vector3(-0.86, 0.6, 2.13), Vector3(0.86, 0.6, 0), Vector3(-0.86, 0.6, 0), Vector3(0.86, 0.6, -2.13), Vector3(-0.86, 0.6, -2.13), Vector3(0, 0.6, 2.13), Vector3(0, 0.6, -2.13)]:
		var p: Vector3 = inv * (b * q)
		if absf(p.x) < 0.86 + margin and absf(p.z) < 2.13 + margin and absf(p.y - 0.6) < 1.2:
			return true
	return false
