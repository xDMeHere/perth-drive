class_name Signals
extends Node3D
## Traffic lights where main roads cross. The map data has no surveyed lights, so which crossings have them is estimated
## from the kinds of road that meet there. Every game with the same clock shows the same colours.

enum {GREEN, AMBER, RED}

const MAIN := ["trunk", "primary", "secondary", "tertiary"]
const GREEN_TIME := 15.0
const AMBER_TIME := 3.5
const CLEAR_TIME := 2.0
const SHOWN := 40

var clock := 0.0
var junctions: Dictionary = {}    # junction -> [[position, heading, phase, half width], ...], one per road in
var _cells: Dictionary = {}       # 200 m cell -> [[junction, approach], ...]
var _poles: Array = []
var _timer := 0.0
var _mats: Dictionary = {}


func setup(junction: PackedInt32Array) -> void:
	var arms := {}
	for k: int in MapData.edge_way:
		var w: Dictionary = MapData.ways[MapData.edge_way[k]]
		if not w.cls in MAIN:
			continue
		var a := MapData.key_from(k)
		var b := MapData.key_to(k)
		for p in [[a, b, true], [b, a, not w.get("oneway", false)]]:
			if junction[p[0]] < 0 and junction[p[1]] >= 0:
				arms.get_or_add(junction[p[1]], []).append([p[0], p[1], w, p[2]])
	for j in arms:
		var names := {}
		for e in arms[j]:
			names[e[2].name] = true
		if arms[j].size() < 3 or names.size() < 2:
			continue
		var first := Vector2.ZERO
		var list := []
		for e in arms[j]:
			var d: Vector3 = (MapData.nodes[e[1]] - MapData.nodes[e[0]]).normalized()
			var f := Vector2(d.x, d.z)
			if first == Vector2.ZERO:
				first = f
			if e[3]:
				list.append([MapData.nodes[e[1]], d, 0 if absf(f.dot(first)) > 0.7 else 1, e[2].width * 0.5])
		var phases := {}
		for e in list:
			phases[e[2]] = true
		if phases.size() < 2:
			continue
		junctions[j] = list
		for e in list:
			_cells.get_or_add(_cell(e[0]), []).append([j, e])
	for c in [["red", Color(1, 0.05, 0.03)], ["amber", Color(1, 0.55, 0.05)], ["green", Color(0.1, 1, 0.35)]]:
		var on := StandardMaterial3D.new()
		on.albedo_color = c[1]
		on.emission_enabled = true
		on.emission = c[1]
		on.emission_energy_multiplier = 5.0
		var off := StandardMaterial3D.new()
		off.albedo_color = c[1].darkened(0.85)
		_mats[c[0]] = [off, on]
	for i in SHOWN:
		_poles.append(_pole())


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 200.0), floori(p.z / 200.0))


func _pole() -> Array:
	var root := Node3D.new()
	root.visible = false
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.06, 0.065)
	dark.roughness = 0.6
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.56, 0.57)
	steel.metallic = 0.5
	steel.roughness = 0.5
	var post := CylinderMesh.new()
	post.top_radius = 0.06
	post.bottom_radius = 0.08
	post.height = 3.9
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 1.0, 0.16)
	var board := BoxMesh.new()
	board.size = Vector3(0.62, 1.3, 0.03)
	for m in [[post, Vector3(0, 1.95, 0), steel], [board, Vector3(0, 3.3, -0.1), dark], [box, Vector3(0, 3.3, -0.19), dark]]:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.position = m[1]
		mi.material_override = m[2]
		mi.visibility_range_end = 250.0
		root.add_child(mi)
	var lamps := []
	for i in 3:
		var mi := MeshInstance3D.new()
		var s := CylinderMesh.new()
		s.top_radius = 0.115
		s.bottom_radius = 0.115
		s.height = 0.05
		mi.mesh = s
		mi.rotation.x = PI * 0.5
		mi.position = Vector3(0, 3.61 - i * 0.31, -0.29)
		root.add_child(mi)
		lamps.append(mi)
	add_child(root)
	return [root, lamps, null]


func _phase(j: int, phase: int) -> int:
	var half := GREEN_TIME + AMBER_TIME + CLEAR_TIME
	var t := fposmod(clock + j * 7.31 - phase * half, half * 2.0)
	return GREEN if t < GREEN_TIME else AMBER if t < GREEN_TIME + AMBER_TIME else RED


## What a driver heading along `d` into junction j sees. -1 if it has no lights.
func state(j: int, d: Vector3) -> int:
	if not junctions.has(j):
		return -1
	var best := 0.6
	var phase := -1
	for e in junctions[j]:
		var s: float = e[1].dot(d)
		if s > best:
			best = s
			phase = e[2]
	return _phase(j, phase) if phase >= 0 else -1


## True if moving from a to b crossed the stop line against a red light.
func ran_red(a: Vector3, b: Vector3) -> bool:
	for c in _around(b):
		var e: Array = c[1]
		var line: Vector3 = e[0] - e[1] * 7.0
		if (a - line).dot(e[1]) < 0.0 and (b - line).dot(e[1]) >= 0.0 and absf((b - line).cross(e[1]).y) < e[3] + 1.0 and absf(b.y - line.y) < 3.0:
			return _phase(c[0], e[2]) == RED
	return false


func _around(p: Vector3) -> Array:
	var out := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			out.append_array(_cells.get(_cell(p) + Vector2i(dx, dz), []))
	return out


func _process(delta: float) -> void:
	clock += delta
	_timer -= delta
	if _timer > 0.0 or _poles.is_empty():
		return
	_timer = 0.2
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var near := _around(eye)
	near.sort_custom(func(a, b): return a[1][0].distance_squared_to(eye) < b[1][0].distance_squared_to(eye))
	for i in SHOWN:
		var p: Array = _poles[i]
		p[0].visible = i < near.size()
		if i >= near.size():
			p[2] = null
			continue
		var e: Array = near[i][1]
		if p[2] != e:
			var d: Vector3 = e[1]
			var at: Vector3 = e[0] - d * 7.0 + Vector3(d.z, 0, -d.x).normalized() * (e[3] + 0.6)
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at - Vector3.UP * 3.0, 1))
			at.y = hit.position.y if hit else at.y
			p[0].global_transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), at)
			p[2] = e if hit else null
		var s := _phase(near[i][0], e[2])
		p[1][0].material_override = _mats.red[int(s == RED)]
		p[1][1].material_override = _mats.amber[int(s == AMBER)]
		p[1][2].material_override = _mats.green[int(s == GREEN)]
