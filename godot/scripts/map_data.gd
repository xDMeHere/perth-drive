extends Node
## Autoload "MapData": places, suburbs, lamps, trees and the joined road network (city to Willetton).
## Read from map/network.bin, which tools/bake_network.tscn makes from map/network.json.
## Godot axes: +X east, -Z north, +Y up, 1 unit = 1 metre.

const CELL := 40.0
const FILE := "res://map/network.bin"

var spawns: Array = []
var suburbs: Array = []
var lamps := PackedVector3Array()
var trees: Array = []
var nodes := PackedVector3Array()
var ways: Array = []
## node index -> Array of node indices you may legally drive to next
var links: Dictionary = {}
## edge_key(a, b) -> index into ways
var edge_way: Dictionary = {}
## Worked out ahead of time by the baking tool: traffic routes, junctions and safe footpaths
var extra: Dictionary = {}
var _grid: Dictionary = {}


func _ready() -> void:
	if FileAccess.file_exists(FILE) and not OS.get_cmdline_user_args().has("bake"):
		var f := FileAccess.open(FILE, FileAccess.READ)
		var d: Dictionary = f.get_var()
		for k in ["spawns", "suburbs", "lamps", "trees", "nodes", "ways", "links", "edge_way", "extra", "_grid"]:
			set(k, d[k])
	else:
		_build(JSON.parse_string(FileAccess.get_file_as_string("res://map/network.json")))


func save() -> void:
	var d := {}
	for k in ["spawns", "suburbs", "lamps", "trees", "nodes", "ways", "links", "edge_way", "extra", "_grid"]:
		d[k] = get(k)
	FileAccess.open(FILE, FileAccess.WRITE).store_var(d)


func _build(d: Dictionary) -> void:
	spawns = d.spawns
	suburbs = d.suburbs
	trees = d.trees
	for l in d.lamps:
		lamps.append(Vector3(l[0], l[1], l[2]))
	for n in d.roads.nodes:
		nodes.append(Vector3(n[0], n[1], n[2]))
	ways = d.roads.ways
	for wi in ways.size():
		var w: Dictionary = ways[wi]
		var ids := PackedInt32Array(w.nodes)
		w.nodes = ids
		w.lanes = int(w.lanes)
		if w.cls == "pedestrian":
			continue
		for i in ids.size() - 1:
			_link(ids[i], ids[i + 1])
			edge_way[edge_key(ids[i], ids[i + 1])] = wi
			if not w.oneway:
				_link(ids[i + 1], ids[i])
				edge_way[edge_key(ids[i + 1], ids[i])] = wi
			# Long pieces go in every cell they pass through.
			var seen := {}
			var steps := ceili(nodes[ids[i]].distance_to(nodes[ids[i + 1]]) / 12.0)
			for s in steps + 1:
				var c := _cell(nodes[ids[i]].lerp(nodes[ids[i + 1]], float(s) / maxi(steps, 1)))
				if not seen.has(c):
					seen[c] = true
					_grid.get_or_add(c, PackedInt32Array())
					var list: PackedInt32Array = _grid[c]
					list.append_array(PackedInt32Array([ids[i], ids[i + 1], wi]))
					_grid[c] = list


## One whole number for the road piece from a to b. Undo it with key_from and key_to.
func edge_key(a: int, b: int) -> int:
	return (a << 24) | b


func key_from(k: int) -> int:
	return k >> 24


func key_to(k: int) -> int:
	return k & 0xffffff


func _link(a: int, b: int) -> void:
	if not links.has(a):
		links[a] = []
	if not links[a].has(b):
		links[a].append(b)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Nearest drivable road: {point, direction, name, cls, distance, oneway, width, a, b}, or {} if none is close.
func nearest_road(p: Vector3, rings := 2, named_only := false, main_only := false) -> Dictionary:
	var found := PackedInt32Array()
	var best_d := INF
	var c := _cell(p)
	for dx in range(-rings, rings + 1):
		for dz in range(-rings, rings + 1):
			var list: PackedInt32Array = _grid.get(c + Vector2i(dx, dz), PackedInt32Array())
			for i in range(0, list.size(), 3):
				var w: Dictionary = ways[list[i + 2]]
				if named_only and w.name == "" or main_only and w.cls == "service":
					continue
				var a := nodes[list[i]]
				var b := nodes[list[i + 1]]
				var d := Geometry3D.get_closest_point_to_segment(p, a, b).distance_squared_to(p)
				if d < best_d and a.distance_squared_to(b) > 0.01:
					best_d = d
					found = PackedInt32Array([list[i], list[i + 1], list[i + 2]])
	if found.is_empty():
		return {}
	var w: Dictionary = ways[found[2]]
	var a := nodes[found[0]]
	var b := nodes[found[1]]
	return {point = Geometry3D.get_closest_point_to_segment(p, a, b), direction = (b - a).normalized(), name = w.name, cls = w.cls,
		distance = sqrt(best_d), oneway = w.oneway, width = w.width, a = found[0], b = found[1]}


func suburb(p: Vector3) -> String:
	var best := ""
	var best_d := INF
	for s in suburbs:
		var d := Vector2(p.x - s[1], p.z - s[2]).length_squared()
		if d < best_d:
			best_d = d
			best = s[0]
	return best


func spawn_transform(i: int) -> Transform3D:
	var s: Dictionary = spawns[i]
	var h := deg_to_rad(s.compass_heading_deg)
	return facing(Vector3(s.position[0], s.position[1], s.position[2]), Vector3(sin(h), 0, -cos(h)))


## Upright transform at p with the nose (+Z) pointing along dir.
func facing(p: Vector3, dir: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p + Vector3.UP * 0.25)
