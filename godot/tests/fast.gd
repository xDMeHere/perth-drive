extends Node
## Drives the real car flat out along the freeway from the city towards Willetton, to prove the map streams in fast enough.
var main: Node3D
var path := PackedVector3Array()
var at := 0
var out := {km = 0.0, top_kmh = 0.0, no_ground_ahead = 0, tiles_missing_within_250m = 0, frames = 0, slow_frames_over_33ms = 0, worst_ms = 0.0, seconds = 0.0, resets = 0}
var _was := Vector3.ZERO
var _slow := 0
var shots := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("secs="):
			give_up = float(a.trim_prefix("secs="))
		elif a:
			shots = a
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.traffic.set_enabled(false)
	main.police.enabled = false
	main.car.player_controlled = false
	# Follow the southbound freeway: always the straightest way on.
	var n := -1
	var best := INF
	for i in MapData.ways.size():
		var w: Dictionary = MapData.ways[i]
		if w.name == "Kwinana Freeway" and w.cls == "motorway":
			var a: int = w.nodes[0]
			var d: Vector3 = MapData.nodes[w.nodes[1]] - MapData.nodes[a]
			if d.z > 0 and absf(MapData.nodes[a].z - 1500.0) < best:
				best = absf(MapData.nodes[a].z - 1500.0)
				n = i
	var a: int = MapData.ways[n].nodes[0]
	var b: int = MapData.ways[n].nodes[1]
	path = [MapData.nodes[a], MapData.nodes[b]]
	for i in 6000:
		var d := (MapData.nodes[b] - MapData.nodes[a]).normalized()
		var pick := -1
		var score := -2.0
		for c in MapData.links.get(b, []):
			var s: float = d.dot((MapData.nodes[c] - MapData.nodes[b]).normalized())
			var w: Dictionary = MapData.ways[MapData.edge_way.get(MapData.edge_key(b, c), 0)]
			if w.cls == "motorway":
				s += 0.5
			if w.name == "Kwinana Freeway":
				s += 1.0
			if s > score:
				score = s
				pick = c
		if pick < 0 or MapData.nodes[pick].z > 12000.0:
			break
		a = b
		b = pick
		path.append(MapData.nodes[b])
	main.world.south.load_now(path[0])
	main.car.place(MapData.facing(path[0], (path[1] - path[0]).normalized()))
	main.camera.snap()
	for i in 60:
		await get_tree().physics_frame
	_was = main.car.global_position
	main.world.south.stats.worst_ms = 0.0
	started = true
	_watch()


## Says what the background loading is doing if nothing arrives for a while.
func _watch() -> void:
	var st: Streamer = main.world.south
	while started:
		await get_tree().create_timer(2.0).timeout
		var q := []
		for t in st._asked:
			var pr := []
			q.append([t, ResourceLoader.load_threaded_get_status(st._path('n', t), pr), pr])
		print('WATCH %.0fs loaded %d want %d asked %s focus %s' % [out.seconds, st.stats.loaded, st.wanted(main.car.global_position, st.load_within).filter(func(t): return not st.tiles.has(t)).size(), q, st.focus.name if st.focus else 'none'])

var started := false
var give_up := 200.0
var slow := []


func _process(delta: float) -> void:
	if started:
		out.frames += 1
		out.seconds += delta
		out.slow_frames_over_33ms += int(delta > 0.0334)
		if delta > 0.0334:
			slow.append([snappedf(out.seconds, 0.1), roundi(delta * 1000), main.world.south.stats.loaded, main.world.south.stats.dropped])
		out.worst_ms = maxf(out.worst_ms, snappedf(delta * 1000, 0.1))


func _physics_process(_d: float) -> void:
	if not started:
		return
	var car: PerthCar = main.car
	var p := car.global_position
	while at < path.size() - 2 and (path[at] - p).dot(path[at + 1] - path[at]) < 0.0:
		at += 1
	var v := car.speed()
	var s := p.distance_to(path[at])
	var aim := path[at]
	var want := 90.0
	var look := 8.0 + v * 0.55
	var found := false
	for i in range(at, mini(at + 250, path.size() - 2)):
		if not found and s >= look:
			aim = path[i]
			found = true
		var k := maxi(i - 3, 0)
		var e := mini(i + 3, path.size() - 1)
		var bend := Vector2(path[i].x - path[k].x, path[i].z - path[k].z).angle_to(Vector2(path[e].x - path[i].x, path[e].z - path[i].z))
		var r := 0.5 * path[k].distance_to(path[e]) / maxf(absf(bend), 0.0001)
		want = minf(want, sqrt(9.0 * r + 2.0 * 9.0 * s))
		s += path[i].distance_to(path[i + 1])
		if s > 420.0:
			break
	var q := car.global_transform.affine_inverse() * aim
	var limit := minf(deg_to_rad(car.max_steer_deg), atan(2.66 * car.cornering / maxf(v * v, 0.1)))
	car.steer = clampf(-atan2(2.66 * 2.0 * q.x, maxf(q.x * q.x + q.z * q.z, 1.0)) / limit, -1, 1)
	car.throttle = clampf((want - v) * 0.4, -1, 1)
	out.km += p.distance_to(_was) / 1000.0
	_was = p
	out.top_kmh = maxf(out.top_kmh, snappedf(v * 3.6, 1))
	if Engine.get_physics_frames() % 10 == 0:
		var f := p + car.linear_velocity.normalized() * 120.0
		f.y = p.y + 30.0
		if get_tree().root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(f, f - Vector3.UP * 90.0, 1)).is_empty():
			out.no_ground_ahead += 1
		for t in main.world.south.wanted(p, 250.0):
			out.tiles_missing_within_250m += int(not main.world.south.tiles.has(t))
	if shots and Engine.get_physics_frames() % 900 == 0:
		get_viewport().get_texture().get_image().save_png(shots.path_join("fast_%d.png" % (Engine.get_physics_frames() / 900)))
	_slow = _slow + 1 if v < 2.0 else 0
	if at >= path.size() - 12 or _slow > 400 or out.seconds > give_up:
		started = false
		out.stopped_at = [roundi(p.x), roundi(p.z), MapData.suburb(p)]
		out.reached_end = at >= path.size() - 12
		out.average_fps = roundi(out.frames / out.seconds)
		out.streamer = main.world.south.stats
		print("SLOW ", slow.slice(0, 60))
		print("FAST ", JSON.stringify(out))
		get_tree().quit()
