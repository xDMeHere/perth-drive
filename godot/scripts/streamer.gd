class_name Streamer
extends Node3D
## Loads the 500 m suburb tiles around the player in the background and frees the ones left behind.
## Far tiles show simple versions; trees close to the camera are swapped for detailed ones.

const TILE := 500.0
const WEST := -2000.0
const SOUTH := 12500.0     # z of the southern edge
const COLUMNS := 15
const ROWS := 23
const NEAR_TREES := 75.0
const KINDS := 5
const LEAF_TINTS := [Color(0.92, 0.95, 0.9), Color(1.0, 1.0, 0.9), Color(0.85, 0.95, 0.8), Color(1.05, 1.0, 0.85), Color(0.8, 0.88, 0.78)]

@export var load_within := 800.0
@export var drop_beyond := 1150.0

var focus: Node3D
var tiles: Dictionary = {}        # Vector2i -> Node3D, loaded tiles
var far: Dictionary = {}          # Vector2i -> Node3D, simple versions
var stats := {loaded = 0, dropped = 0, worst_ms = 0.0}

var _asked: Dictionary = {}       # Vector2i -> true while loading in the background
var _far_left: Array = []
var _tree_cells: Dictionary = {}  # 50 m cell -> [tile, x, y, z, height, kind, ...]
var _near: Array[MultiMeshInstance3D] = []
var _eye := Vector3.INF
var _timer := 0.0


func _ready() -> void:
	for k in KINDS:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _multimesh("near", k)
		mi.multimesh.instance_count = 400
		mi.multimesh.visible_instance_count = 0
		mi.custom_aabb = AABB(Vector3(-20000, -100, -20000), Vector3(40000, 400, 40000))
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_near.append(mi)
	for x in COLUMNS:
		for y in ROWS:
			if ResourceLoader.exists(_path("f", Vector2i(x, y))):
				_far_left.append(Vector2i(x, y))
	_city_trees()


func _path(kind: String, t: Vector2i) -> String:
	return "res://south/tiles/%s_%d_%d.scn" % [kind, t.x, t.y]


func _multimesh(lod: String, kind: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = load("res://nature/tree%d_%s.res" % [kind, lod])
	return mm


## Distance from p to the nearest edge of a tile (0 inside).
func _distance(t: Vector2i, p: Vector3) -> float:
	var x := WEST + t.x * TILE
	var z := SOUTH - (t.y + 1) * TILE
	return Vector2(maxf(maxf(x - p.x, p.x - x - TILE), 0.0), maxf(maxf(z - p.z, p.z - z - TILE), 0.0)).length()


func wanted(p: Vector3, reach: float) -> Array:
	var out := []
	var c := Vector2i(floori((p.x - WEST) / TILE), floori((SOUTH - p.z) / TILE))
	var n := ceili(reach / TILE)
	for x in range(maxi(c.x - n, 0), mini(c.x + n, COLUMNS - 1) + 1):
		for y in range(maxi(c.y - n, 0), mini(c.y + n, ROWS - 1) + 1):
			var t := Vector2i(x, y)
			if _distance(t, p) < reach and ResourceLoader.exists(_path("n", t)):
				out.append(t)
	out.sort_custom(func(a, b): return _distance(a, p) < _distance(b, p))
	return out


## Waits until everything close to p is there. Use when the player is moved somewhere new.
func load_now(p: Vector3, reach := 450.0) -> void:
	for t in wanted(p, reach):
		if not tiles.has(t):
			_add(t, ResourceLoader.load_threaded_get(_path("n", t)) if _asked.has(t) else load(_path("n", t)))
	_trees_near(p)


func _process(delta: float) -> void:
	# Distant versions first, a few per frame.
	for i in mini(6, _far_left.size()):
		var t: Vector2i = _far_left.pop_back()
		var n: Node3D = load(_path("f", t)).instantiate()
		add_child(n)
		far[t] = n
		n.visible = not tiles.has(t)
	if focus == null:
		return
	var start := Time.get_ticks_usec()
	for t in _asked.keys():
		var s := ResourceLoader.load_threaded_get_status(_path("n", t))
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			_add(t, ResourceLoader.load_threaded_get(_path("n", t)))
			break  # one per frame
		elif s == ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_msec() - _asked[t] > 4000 and _distance(t, focus.global_position) < 400.0:
			stats.rescued = stats.get("rescued", 0) + 1
			_add(t, ResourceLoader.load(_path("n", t), "", ResourceLoader.CACHE_MODE_IGNORE))
			break
		elif s != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_error("Tile %s failed to load" % t)
			_asked.erase(t)
	_note("add", start)
	var mark := Time.get_ticks_usec()
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		var p := focus.global_position
		for t in wanted(p, load_within):
			if not tiles.has(t) and not _asked.has(t) and _asked.size() < 3:
				ResourceLoader.load_threaded_request(_path("n", t))
				_asked[t] = Time.get_ticks_msec()
		for t in tiles.keys():
			if _distance(t, p) > drop_beyond:
				_drop(t)
				break
	_note("ask", mark)
	mark = Time.get_ticks_usec()
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else focus.global_position
	if eye.distance_to(_eye) > 6.0:
		_trees_near(eye)
	_note("trees", mark)
	stats.worst_ms = maxf(stats.worst_ms, (Time.get_ticks_usec() - start) / 1000.0)


func _note(what: String, since: int) -> void:
	stats[what] = maxf(stats.get(what, 0.0), (Time.get_ticks_usec() - since) / 1000.0)


func _add(t: Vector2i, scene: PackedScene) -> void:
	_asked.erase(t)
	var n: Node3D = scene.instantiate()
	var list: PackedFloat32Array = n.get_meta("trees")
	var world := PackedFloat32Array(list)
	for i in range(0, list.size(), 5):
		world[i] += n.position.x
		world[i + 2] += n.position.z
	_plant(world, n, n.position, t)
	add_child(n)
	tiles[t] = n
	if far.has(t):
		far[t].visible = false
	stats.loaded += 1
	_eye = Vector3.INF


func _drop(t: Vector2i) -> void:
	tiles[t].queue_free()
	tiles.erase(t)
	for c in _tree_cells.keys():
		_tree_cells[c].erase(t)
	if far.has(t):
		far[t].visible = true
	stats.dropped += 1


# ---------------------------------------------------------------- trees

func _shape(x: float, z: float, h: float, kind: int) -> Basis:
	var r := absf(sin(x * 12.9898 + z * 78.233) * 43758.5453)
	var wide := 0.85 + fposmod(r * 7.0, 0.4)
	if kind == 4:
		wide *= 1.5
	return Basis(Vector3.UP, fposmod(r, TAU)).scaled(Vector3(h * wide, h, h * wide))


func _kind(h: float, k: float) -> int:
	return 4 if h < 2.6 else int(k)


## Mid-distance trees for one tile, and a list of them for the detailed set.
func _plant(list: PackedFloat32Array, parent: Node3D, origin: Vector3, key: Variant) -> void:
	var count := PackedInt32Array([0, 0, 0, 0, 0])
	for i in range(0, list.size(), 5):
		count[_kind(list[i + 3], list[i + 4])] += 1
	var mm := []
	for k in KINDS:
		var m := _multimesh("mid", k)
		m.instance_count = count[k]
		mm.append(m)
		count[k] = 0
	for i in range(0, list.size(), 5):
		var p := Vector3(list[i], list[i + 1], list[i + 2])
		var k := _kind(list[i + 3], list[i + 4])
		mm[k].set_instance_transform(count[k], Transform3D(_shape(p.x, p.z, list[i + 3], k), p - origin))
		mm[k].set_instance_color(count[k], _tint(p))
		count[k] += 1
		var c := Vector2i(floori(p.x / 50.0), floori(p.z / 50.0))
		var cell: Dictionary = _tree_cells.get_or_add(c, {})
		var a: PackedFloat32Array = cell.get(key, PackedFloat32Array())
		a.append_array(PackedFloat32Array([p.x, p.y, p.z, list[i + 3], k]))
		cell[key] = a
	for k in KINDS:
		if count[k]:
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm[k]
			mi.visibility_range_end = 1900.0
			parent.add_child(mi)


func _tint(p: Vector3) -> Color:
	return LEAF_TINTS[int(absf(p.x * 3.7 + p.z * 1.3)) % LEAF_TINTS.size()]


func _city_trees() -> void:
	var by_tile := {}
	for t in MapData.trees:
		var c := Vector2i(floori(t[0] / 400.0), floori(t[2] / 400.0))
		var a: PackedFloat32Array = by_tile.get(c, PackedFloat32Array())
		a.append_array(PackedFloat32Array([t[0], t[1], t[2], t[3], int(absf(t[0] * 1.7 + t[2] * 2.3)) % 4]))
		by_tile[c] = a
	for c in by_tile:
		var n := Node3D.new()
		n.position = Vector3(c.x * 400.0 + 200.0, 0, c.y * 400.0 + 200.0)
		_plant(by_tile[c], n, n.position, "city")
		add_child(n)


func _trees_near(eye: Vector3) -> void:
	_eye = eye
	RenderingServer.global_shader_parameter_set("tree_eye", eye)
	var n := PackedInt32Array([0, 0, 0, 0, 0])
	var c := Vector2i(floori(eye.x / 50.0), floori(eye.z / 50.0))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var cell: Dictionary = _tree_cells.get(c + Vector2i(dx, dz), {})
			for key in cell:
				var a: PackedFloat32Array = cell[key]
				for i in range(0, a.size(), 5):
					var p := Vector3(a[i], a[i + 1], a[i + 2])
					var k := int(a[i + 4])
					if n[k] < 400 and p.distance_squared_to(eye) < NEAR_TREES * NEAR_TREES:
						_near[k].multimesh.set_instance_transform(n[k], Transform3D(_shape(p.x, p.z, a[i + 3], k), p))
						_near[k].multimesh.set_instance_color(n[k], _tint(p))
						n[k] += 1
	for k in KINDS:
		_near[k].multimesh.visible_instance_count = n[k]


## Street lamps in loaded tiles near p, for the moving night lights.
func lamps_near(p: Vector3, reach: float) -> Array:
	var out := []
	for t in tiles:
		if _distance(t, p) > reach:
			continue
		var n: Node3D = tiles[t]
		var l: PackedFloat32Array = n.get_meta("lamps")
		for i in range(0, l.size(), 5):
			var q := n.position + Vector3(l[i] + cos(l[i + 3]) * 0.24 * l[i + 4], l[i + 1] + l[i + 4] * 0.97, l[i + 2] - sin(l[i + 3]) * 0.24 * l[i + 4])
			var d := q.distance_squared_to(p)
			if d < reach * reach:
				out.append([d, q])
	return out
