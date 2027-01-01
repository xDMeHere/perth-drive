extends Node3D
## Works out traffic routes, junctions and safe footpaths for the whole map, with every building present.
## Godot --headless --path godot res://tools/bake_network.tscn -- bake

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	add_child(preload("res://map/perth_collision.glb").instantiate())
	for f in DirAccess.get_files_at("res://south/tiles"):
		if f.begins_with("n_"):
			var n: Node3D = load("res://south/tiles/" + f).instantiate()
			for c in n.get_children():
				if not c is StaticBody3D:
					c.free()
			add_child(n)
	print("loaded ", Time.get_ticks_msec() - t0, " ms")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var traffic := Traffic.new()
	add_child(traffic)
	traffic._prepare()
	print("routes ", traffic.routes.size(), " blocked ", traffic.stats.blocked_roads.size(), " ms ", Time.get_ticks_msec() - t0)
	MapData.extra = {routes = traffic.routes, junction = traffic.junction, oneways = traffic._oneways, edges = traffic._edges, edge_cells = traffic._edge_cells}
	_footpaths()
	MapData.save()
	print("NETWORK saved ", FileAccess.get_file_as_bytes(MapData.FILE).size() / 1e6, " MB, ", Time.get_ticks_msec() - t0, " ms")
	get_tree().quit()


## Both sides of every street where a person fits: key of the piece walked with the road on the right -> the next pieces.
func _footpaths() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	q.shape = box
	q.collision_mask = 2
	var ok := {}
	for w in MapData.ways:
		if w.cls in ["motorway", "trunk", "service"] and w.name != "Canning Highway" or w.bridge and w.cls == "motorway":
			continue
		for i in w.nodes.size() - 1:
			for p in [[w.nodes[i], w.nodes[i + 1]], [w.nodes[i + 1], w.nodes[i]]]:
				var a := MapData.nodes[p[0]]
				var b := MapData.nodes[p[1]]
				var d := b - a
				if d.length() < 0.3:
					continue
				var side := Vector3(d.z, 0, -d.x).normalized()
				var off := 0.0 if w.cls == "pedestrian" else -0.9 if w.bridge else 1.5
				box.size = Vector3(0.6, 0.9, d.length())
				q.transform = Transform3D(Basis.looking_at(-d.normalized()), (a + b) * 0.5 + side * (w.width * 0.5 + off) * (0.0 if w.cls == "pedestrian" else 1.0) + Vector3.UP * 1.1)
				if space.intersect_shape(q, 1).is_empty():
					ok[MapData.edge_key(p[0], p[1])] = w.width * 0.5 + off if w.cls != "pedestrian" else 0.0
	var near := {}
	for k in ok:
		near.get_or_add(MapData.key_from(k), []).append(MapData.key_to(k))
	var next := {}
	for k in ok:
		var a := MapData.key_from(k)
		var b := MapData.key_to(k)
		var d := MapData.nodes[b] - MapData.nodes[a]
		var best := -1
		var least := INF
		# Keep the road on the same side: take the sharpest turn towards our own side.
		for c in near.get(b, []):
			if c == a:
				continue
			var e := MapData.nodes[c] - MapData.nodes[b]
			var turn := Vector2(d.x, d.z).angle_to(Vector2(e.x, e.z))
			if turn < least:
				least = turn
				best = c
		next[k] = best
	var cells := {}
	for k in ok:
		var m := (MapData.nodes[MapData.key_from(k)] + MapData.nodes[MapData.key_to(k)]) * 0.5
		cells.get_or_add(Vector2i(floori(m.x / 40.0), floori(m.z / 40.0)), PackedInt64Array())
		var l: PackedInt64Array = cells[Vector2i(floori(m.x / 40.0), floori(m.z / 40.0))]
		l.append(k)
		cells[Vector2i(floori(m.x / 40.0), floori(m.z / 40.0))] = l
	MapData.extra.walk = ok
	MapData.extra.walk_next = next
	MapData.extra.walk_cells = cells
	print("footpath pieces ", ok.size())
