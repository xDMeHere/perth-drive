extends Node3D
## Measures the road surface a wheel would feel, in both directions along every drivable road.
## A bump is how far the road rises above or dips below the straight line between points 3 m either side.
## -- south for the suburbs (loads tile by tile); otherwise the city.

func _ready() -> void:
	var south := "south" in OS.get_cmdline_user_args()
	var st: Streamer
	if south:
		st = Streamer.new()
		add_child(st)
		st.set_process(false)
	else:
		add_child(load("res://map/perth_collision.glb").instantiate())
	await get_tree().physics_frame
	await get_tree().physics_frame
	var by := {}
	for i in MapData.ways.size():
		var w: Dictionary = MapData.ways[i]
		if w.cls in ["service", "pedestrian"]:
			continue
		var p: Vector3 = MapData.nodes[w.nodes[w.nodes.size() / 2]]
		if (p.z > 1000.0) == south:
			by.get_or_add(Vector2i(floori(p.x / 500.0), floori(p.z / 500.0)), []).append(w)
	var hist := {}
	var worst := []
	var why := {}
	var space := get_world_3d().direct_space_state
	for c in by:
		if south:
			for t in st.tiles.keys():
				st._drop(t)
			st.load_now(Vector3(c.x * 500.0 + 250.0, 0, c.y * 500.0 + 250.0), 420.0)
			await get_tree().physics_frame
			await get_tree().physics_frame
		for w in by[c]:
			var side: float = 1.6 if w.width > 5.0 else 0.0
			var line := PackedVector3Array()
			for k in w.nodes.size() - 1:
				var a: Vector3 = MapData.nodes[w.nodes[k]]
				var b: Vector3 = MapData.nodes[w.nodes[k + 1]]
				var n := maxi(1, roundi(a.distance_to(b) / 0.5))
				var d := (b - a).normalized()
				for m in n:
					line.append(a.lerp(b, float(m) / n) + Vector3(d.z, 0, -d.x) * side)
			var h := PackedFloat32Array()
			var on := []
			var s := PackedFloat32Array()
			var run := 0.0
			for k in line.size():
				var q := PhysicsRayQueryParameters3D.create(line[k] + Vector3.UP * 1.5, line[k] - Vector3.UP * 2.5, 1)
				var hit := space.intersect_ray(q)
				h.append(hit.position.y if hit else NAN)
				on.append(str(hit.collider.name) if hit else "-")
				if k:
					run += Vector2(line[k].x - line[k - 1].x, line[k].z - line[k - 1].z).length()
				s.append(run)
			var j := 0
			var l := 0
			for k in line.size():
				while j < k and s[k] - s[j + 1] >= 3.0:
					j += 1
				while l < line.size() - 1 and s[l] - s[k] < 3.0:
					l += 1
				if s[k] - s[j] < 2.5 or s[l] - s[k] < 2.5 or is_nan(h[k]) or is_nan(h[j]) or is_nan(h[l]):
					continue
				var bump := absf(h[k] - lerpf(h[j], h[l], (s[k] - s[j]) / (s[l] - s[j])))
				var g: Array = hist.get_or_add(w.cls, [0, 0, 0, 0, 0])
				g[0] += 1
				g[1] += int(bump > 0.03)
				g[2] += int(bump > 0.06)
				g[3] += int(bump > 0.12)
				g[4] += int(bump > 0.25)
				if bump > 0.05:
					var tag := "%s>%s>%s" % [on[j], on[k], on[l]]
					why[tag] = why.get(tag, 0) + 1
				if bump > 0.12:
					worst.append([snappedf(bump, 0.01), roundi(line[k].x), roundi(line[k].z), w.name, w.cls, on[j], on[k], on[l], snappedf(h[j], 0.01), snappedf(h[k], 0.01), snappedf(h[l], 0.01), snappedf(line[k].y, 0.01)])
	for k in hist:
		var g: Array = hist[k]
		print("BUMPS %-14s %6.1f km  over 3cm %5.2f%%  6cm %5.2f%%  12cm %5.2f%%  25cm %5.2f%%" % [k, g[0] * 0.0005, 100.0 * g[1] / g[0], 100.0 * g[2] / g[0], 100.0 * g[3] / g[0], 100.0 * g[4] / g[0]])
	worst.sort_custom(func(a, b): return a[0] > b[0])
	var seen := {}
	print("WHY ", why)
	for x in worst:
		if not seen.has(x[3]) and seen.size() < 14:
			seen[x[3]] = 1
			print("WORST ", x)
	get_tree().quit()
