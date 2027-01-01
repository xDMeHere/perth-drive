class_name StreetSigns
extends Node3D
## Real street names on corner posts near the player, and real building names on walls.

const MOST := 16
const REACH := 110.0

var focus: Callable                # returns the player's position
var _posts: Dictionary = {}        # node -> Node3D
var _names := {}                   # 200 m square -> [[x, y, z, heading, text], ...]
var _shown := {}                   # square -> Node3D
var _timer := 0.0
var _post := CylinderMesh.new()
var _blade := BoxMesh.new()
var _steel := StandardMaterial3D.new()
var _white := StandardMaterial3D.new()


func _ready() -> void:
	_steel.albedo_color = Color(0.55, 0.57, 0.58)
	_steel.metallic = 0.6
	_steel.roughness = 0.4
	_white.albedo_color = Color(0.93, 0.93, 0.9)
	_white.roughness = 0.5
	_post.top_radius = 0.035
	_post.bottom_radius = 0.035
	_post.height = 3.2
	_post.radial_segments = 8
	_post.material = _steel
	_blade.size = Vector3(1, 0.2, 0.03)
	_blade.material = _white
	for s in JSON.parse_string(FileAccess.get_file_as_string("res://map/signs.json")):
		_names.get_or_add(Vector2i(floori(s[0] / 200.0), floori(s[2] / 200.0)), []).append(s)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.7
	var at: Vector3 = focus.call()
	for n in _posts.keys():
		if MapData.nodes[n].distance_to(at) > REACH * 1.4:
			_posts[n].queue_free()
			_posts.erase(n)
	var c := Vector2i(floori(at.x / 200.0), floori(at.z / 200.0))
	for k in _shown.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > 1:
			_shown[k].queue_free()
			_shown.erase(k)
	for x in range(-1, 2):
		for y in range(-1, 2):
			var k := c + Vector2i(x, y)
			if _names.has(k) and not _shown.has(k):
				_shown[k] = _buildings(_names[k])
				return                # one square at a time
	var found := []
	for n in _corners(at):
		if not _posts.has(n):
			found.append(n)
	found.sort_custom(func(a: int, b: int) -> bool: return MapData.nodes[a].distance_squared_to(at) < MapData.nodes[b].distance_squared_to(at))
	for n in found.slice(0, 2):
		if _posts.size() < MOST:
			_posts[n] = _stand(n)


## Junctions of two differently named streets, one for each crossing.
func _corners(at: Vector3) -> Array:
	var out := []
	var seen := {}
	var c := MapData._cell(at)
	var r := ceili(REACH / MapData.CELL)
	for x in range(-r, r + 1):
		for y in range(-r, r + 1):
			var list: PackedInt32Array = MapData._grid.get(c + Vector2i(x, y), PackedInt32Array())
			for i in range(0, list.size(), 3):
				var name: String = MapData.ways[list[i + 2]].name
				if name == "" or MapData.ways[list[i + 2]].cls in ["motorway", "motorway_link", "service"]:
					continue
				for n in [list[i], list[i + 1]]:
					var d: Dictionary = seen.get_or_add(n, {})
					if not d.has(name):
						d[name] = list[i + 1] if n == list[i] else list[i]
	var names_at := []
	for n in seen:
		if seen[n].size() > 1 and MapData.nodes[n].distance_to(at) < REACH:
			var key: Array = seen[n].keys()
			key.sort()
			if names_at.any(func(q: Array) -> bool: return q[0] == key and q[1].distance_to(MapData.nodes[n]) < 45.0):
				continue
			names_at.append([key, MapData.nodes[n]])
			out.append(n)
			_arms[n] = seen[n]
	return out


var _arms := {}


func _stand(n: int) -> Node3D:
	var root := Node3D.new()
	var at := MapData.nodes[n]
	var dirs := []
	var wide := 4.0
	for name in _arms[n]:
		var d: Vector3 = MapData.nodes[_arms[n][name]] - at
		dirs.append([name, Vector3(d.x, 0, d.z).normalized()])
		var k := MapData.edge_key(n, _arms[n][name])
		if not MapData.edge_way.has(k):
			k = MapData.edge_key(_arms[n][name], n)
		if MapData.edge_way.has(k):
			wide = maxf(wide, MapData.ways[MapData.edge_way[k]].width)
	# In the quarter between the two streets, just behind the kerb.
	var out: Vector3 = dirs[0][1] + dirs[1][1]
	if out.length() < 0.35:
		out = dirs[0][1].cross(Vector3.UP)
	var sine := maxf(absf(dirs[0][1].cross(dirs[1][1]).y), 0.45)
	var p := at + out.normalized() * minf((wide * 0.5 + 1.6) * 1.35 / sine, 17.0)
	var road := MapData.nearest_road(p, 1)
	if road and road.distance < road.width * 0.5 + 0.7:
		p += (p - road.point).normalized() * (road.width * 0.5 + 1.2 - road.distance) if road.distance > 0.1 else Vector3.ZERO
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p - Vector3.UP * 6.0, 1 | 2))
	add_child(root)
	root.global_position = hit.position if hit and hit.position.y < at.y + 2.0 else p
	root.visible = not hit.is_empty() and hit.position.y < at.y + 2.0
	var post := MeshInstance3D.new()
	post.mesh = _post
	post.position.y = 1.6
	root.add_child(post)
	var up := 3.05
	for d in dirs.slice(0, 2):
		var arm := Node3D.new()
		arm.position.y = up
		arm.rotation.y = atan2(-d[1].z, d[1].x)
		up -= 0.24
		root.add_child(arm)
		var long: float = 0.3 + 0.098 * d[0].length()
		var b := MeshInstance3D.new()
		b.mesh = _blade
		b.scale.x = long
		b.position.x = long * 0.5 + 0.04
		arm.add_child(b)
		for side in [0, 1]:
			var l := _text(d[0].to_upper(), 0.0026, 48, Color(0.05, 0.05, 0.06))
			l.position = Vector3(long * 0.5 + 0.04, 0, 0.02 if side == 0 else -0.02)
			l.rotation.y = PI * side
			l.visibility_range_end = 70.0
			arm.add_child(l)
	return root


func _text(t: String, px: float, size: int, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = px
	l.modulate = c
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return l


func _buildings(list: Array) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	for s in list:
		var big: float = clampf(s[5] * 0.75 / maxf(s[4].length() * 0.55, 1.0), 0.28, 0.95)
		var l := _text(s[4], big / 64.0, 64, Color(0.96, 0.96, 0.93))
		l.outline_size = 10
		l.outline_modulate = Color(0.05, 0.07, 0.1)
		l.shaded = false
		l.visibility_range_end = 220.0
		root.add_child(l)
		l.position = Vector3(s[0], s[1], s[2])
		l.rotation.y = s[3]
	return root
