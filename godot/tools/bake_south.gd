extends SceneTree
## Turns build_cache/chunks/*.bin into streamable tiles.  Godot --headless --path godot -s tools/bake_south.gd -- part parts

var _mats := {}


func _mat(n: String) -> Material:
	if not _mats.has(n):
		_mats[n] = load("res://south/mat/%s.tres" % n)
		assert(_mats[n] != null, n)
	return _mats[n]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := ProjectSettings.globalize_path("res://").path_join("../build_cache/chunks/")
	var files := DirAccess.get_files_at(src)
	var n := 0
	var bytes := 0
	for i in files.size():
		if i % int(args[1]) == int(args[0]) and files[i].ends_with(".bin"):
			bytes += _bake(src + files[i])
			n += 1
	print("BAKED part %s: %d tiles, %.1f MB" % [args[0], n, bytes / 1e6])
	quit()


func _bake(path: String) -> int:
	var raw := FileAccess.get_file_as_bytes(path)
	var jl := raw.decode_u32(0)
	var d: Dictionary = JSON.parse_string(raw.slice(4, 4 + jl).get_string_from_utf8())
	var body := raw.slice(4 + jl)
	var part := func(a: Array) -> PackedByteArray: return body.slice(a[0], a[0] + a[1])
	var at := Vector3(d.origin[0], 0, d.origin[2])
	var near := Node3D.new()
	near.name = "Near"
	near.position = at
	var far := Node3D.new()
	far.name = "Far"
	far.position = at
	var sets := {roads = ArrayMesh.new(), buildings = ArrayMesh.new()}
	for s in d.surf:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = part.call(s.v).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = part.call(s.n).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = part.call(s.u).to_vector2_array()
		if s.c:
			a[Mesh.ARRAY_COLOR] = part.call(s.c).to_color_array()
		a[Mesh.ARRAY_INDEX] = part.call(s.f).to_int32_array()
		var name: String = s.node
		var mesh: ArrayMesh = sets.roads if name.begins_with("road_") else sets.buildings if name.begins_with("bld_") else ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		var i := mesh.get_surface_count() - 1
		if name == "ground":
			var m: ShaderMaterial = _mat("ground").duplicate()
			var img := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, part.call(d.arr.mask))
			img.generate_mipmaps()
			m.set_shader_parameter("mask", ImageTexture.create_from_image(img))
			mesh.surface_set_material(0, m)
			_add(near, "Ground", mesh, false)
		elif name.begins_with("far"):
			mesh.surface_set_material(0, _mat(s.mat))
			_add(far, name, mesh, false, 3600.0 if name == "far_low" else 0.0)
		else:
			mesh.surface_set_material(i, _mat(s.mat))
	for k in sets:
		if sets[k].get_surface_count():
			_add(near, k.capitalize(), sets[k], k == "buildings")
	# collision
	var hm := HeightMapShape3D.new()
	hm.map_width = 101
	hm.map_depth = 101
	var h: PackedFloat32Array = part.call(d.arr.height).to_float32_array()
	for i in h.size():
		h[i] /= 5.0
	hm.map_data = h
	var gb := _body(near, "GroundBody", 1)
	_shape(gb, hm).scale = Vector3.ONE * 5.0
	if d.arr.has("road_col"):
		_shape(gb, _concave(part.call(d.arr.road_col).to_vector3_array()))
	var solid := PackedVector3Array()
	if d.arr.has("solid_col"):
		solid = part.call(d.arr.solid_col).to_vector3_array()
	var trees := PackedFloat32Array()
	if d.arr.has("trees"):
		trees = part.call(d.arr.trees).to_float32_array()
		for i in range(0, trees.size(), 5):
			if trees[i + 3] > 3.0:
				_post(solid, Vector3(trees[i], trees[i + 1], trees[i + 2]), trees[i + 3] * 0.028, 2.5)
	var lamps := PackedFloat32Array()
	if d.arr.has("lamps"):
		lamps = part.call(d.arr.lamps).to_float32_array()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = load("res://nature/lamp.res")
		mm.instance_count = lamps.size() / 5
		for i in mm.instance_count:
			var p := Vector3(lamps[i * 5], lamps[i * 5 + 1], lamps[i * 5 + 2])
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, lamps[i * 5 + 3]).scaled(Vector3.ONE * lamps[i * 5 + 4]), p))
			_post(solid, p, 0.1, 4.0)
		var li := MultiMeshInstance3D.new()
		li.name = "Lamps"
		li.multimesh = mm
		li.visibility_range_end = 900.0
		near.add_child(li)
		li.owner = near
	if solid:
		_shape(_body(near, "SolidBody", 2), _concave(solid))
	near.set_meta("trees", trees)
	near.set_meta("lamps", lamps)
	var total := 0
	for t in [[near, "n"], [far, "f"]]:
		var ps := PackedScene.new()
		ps.pack(t[0])
		var out := "res://south/tiles/%s_%d_%d.scn" % [t[1], d.x, d.y]
		assert(ResourceSaver.save(ps, out, ResourceSaver.FLAG_COMPRESS) == OK)
		total += FileAccess.get_file_as_bytes(out).size()
		t[0].free()
	return total


func _post(s: PackedVector3Array, p: Vector3, r: float, h: float) -> void:
	var c := [p + Vector3(-r, -0.3, -r), p + Vector3(r, -0.3, -r), p + Vector3(r, -0.3, r), p + Vector3(-r, -0.3, r)]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var u := Vector3.UP * (h + 0.3)
		s.append_array(PackedVector3Array([a, b, b + u, a, b + u, a + u]))


func _concave(f: PackedVector3Array) -> ConcavePolygonShape3D:
	var c := ConcavePolygonShape3D.new()
	c.backface_collision = true
	c.set_faces(f)
	return c


func _body(root: Node, n: String, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = n
	b.collision_layer = layer
	b.collision_mask = 0
	root.add_child(b)
	b.owner = root
	return b


func _shape(b: StaticBody3D, s: Shape3D) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = s
	b.add_child(c, true)
	c.owner = b.owner
	return c


func _add(root: Node, n: String, mesh: Mesh, shadow: bool, end := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.visibility_range_end = end
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.owner = root
