extends Node3D
## Watches the traffic around each starting place, then parks in front of it and rams it.
## Godot --headless --path godot --fixed-fps 60 res://tests/traffic.tscn -- secs=60 seed=7 first=0 last=6 meet=1
## Split it by place (first/last) to run parts side by side; meet=0 skips parking and ramming.

var opt := {secs = 90, seed = 7, count = 70, first = 0, last = 6, meet = 1}
var t: Traffic
var car: PerthCar
var out := {cars_avg = 0.0, avg_kmh = 0.0, km = 0.0, stopped_pct = 0.0, overlaps = {}, off_road = {}, in_wall = {}, wrong_way = {}, jumps = {}, long_waits = {}}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and opt.has(kv[0]):
			opt[kv[0]] = int(kv[1])
	add_child(load("res://map/perth_collision.glb").instantiate())
	car = load("res://scenes/car.tscn").instantiate()
	car.player_controlled = false
	add_child(car)
	t = Traffic.new()
	t.car_count = opt.count
	t.player = car
	add_child(t)
	t.seed_with(opt.seed)
	var t0 := Time.get_ticks_msec()
	await _wait(3)
	out.prepare_ms = Time.get_ticks_msec() - t0
	out.blocked_roads = JSON.stringify(t.stats.blocked_roads)
	out.routes_kept_pct = snappedf(100.0 * t.routes.size() / MapData.edge_way.size(), 0.1)
	var n := 0
	var moving := 0
	var samples := 0
	var last := {}
	car.freeze = true
	for place in range(opt.first, opt.last + 1):
		# Watch from above, out of the way.
		car.global_position = MapData.spawn_transform(place).origin + Vector3.UP * 90.0
		t.refill()
		last.clear()
		for f in opt.secs * 60:
			await get_tree().physics_frame
			n += 1
			if f % 10 or f < 60:
				continue
			out.cars_avg += t.cars.size()
			for c in t.cars:
				samples += 1
				moving += int(c.speed > 0.3)
				out.avg_kmh += c.speed * 3.6
				var p := c.global_position
				if last.has(c):
					var d: float = p.distance_to(last[c])
					out.km += d / 1000.0
					if d > c.speed / 6.0 + 1.2:
						_note("jumps", c, p)
				last[c] = p
				if c.still > 25.0:
					_note("long_waits", c, p)
				if f % 60 == 0:
					_check(c, p)
	out.cars_avg = snappedf(out.cars_avg / maxf(n / 10.0, 1.0), 0.1)
	out.avg_kmh = snappedf(out.avg_kmh / maxi(samples, 1), 0.1)
	out.stopped_pct = snappedf(100.0 - 100.0 * moving / maxi(samples, 1), 0.1)
	out.km = snappedf(out.km, 0.1)
	out.think_ms = snappedf(t.stats.think_usec / 1000.0 / maxi(n, 1), 0.01)
	out.move_ms = snappedf(t.stats.move_usec / 1000.0 / maxi(n, 1), 0.01)
	for k in out:
		if out[k] is Dictionary:
			out[k] = [out[k].size(), out[k].values().slice(0, 9)]
	if opt.meet:
		await _encounters()
	print("TRAFFIC ", JSON.stringify(out))
	get_tree().quit()


func _note(kind: String, c: TrafficCar, p: Vector3, more := "") -> void:
	if not out[kind].has(c.get_instance_id()):
		out[kind][c.get_instance_id()] = "%d %.1f %d %s %s" % [p.x, p.y, p.z, MapData.nearest_road(p, 1, true).get("name", ""), more]


func _check(c: TrafficCar, p: Vector3) -> void:
	for o in t.cars:
		if o.get_instance_id() > c.get_instance_id() and o.global_position.distance_squared_to(p) < 25.0 and (t._touch(c.global_transform, o.global_transform, -0.1) or t._touch(o.global_transform, c.global_transform, -0.1)):
			_note("overlaps", c, p, "%.0f/%.0f km/h %d deg" % [c.speed * 3.6, o.speed * 3.6, rad_to_deg(c.global_basis.z.angle_to(o.global_basis.z))])
	var best := INF
	for w in c.pts.size() - 1:
		best = minf(best, Geometry3D.get_closest_point_to_segment(p, c.pts[w], c.pts[w + 1]).distance_to(p))
	if best > 2.2:
		_note("off_road", c, p, "%.1f m" % best)
	var a := c.ids[c.at]
	if MapData.nodes[a].distance_to(MapData.nodes[c.ids[c.at + 1]]) > 4.0 and c.global_basis.z.dot((MapData.nodes[c.ids[c.at + 1]] - MapData.nodes[a]).normalized()) < -0.2:
		_note("wrong_way", c, p)
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1.5, 0.5, 4.0)
	q.shape = s
	q.transform = c.global_transform * Transform3D(Basis(), Vector3(0, 1.0, 0))
	q.collision_mask = 2
	var hit := get_world_3d().direct_space_state.intersect_shape(q, 1)
	if hit:
		_note("in_wall", c, p, hit[0].collider.name)


func _encounters() -> void:
	# Park across the lane ahead of moving cars, several times; nobody should drive into us.
	var res := {parked_tries = 0, parked_hits = 0, rams = []}
	for i in 12:
		t.clear_around(car.global_position, 1e6)
		var sp := MapData.spawn_transform(i % 7)
		car.freeze = true
		car.place(sp)
		t._fill = 20
		await _wait(120)
		var target: TrafficCar = _moving_car(45.0)
		if target == null:
			continue
		var spot := _ahead(target, 40.0)
		for c in t.cars.duplicate():
			if c != target and c.global_position.distance_to(spot) < 45.0:
				t._remove(c)
		car.place(Transform3D(Basis(Vector3.UP, target.yaw + 1.2), spot + Vector3.UP * 0.1))
		res.parked_tries += 1
		await _wait(60 * 9)
		for c in t.cars:
			if c.loose or t._touch(car.global_transform, c.global_transform, -0.05):
				res.parked_hits += 1
				res.get_or_add("who", []).append([c == target, c.loose, roundi(c.speed * 3.6), snappedf(c.global_position.distance_to(car.global_position), 0.1), roundi(rad_to_deg(c.global_basis.z.angle_to(car.global_basis.z))), _xz(c.global_position)])
				break
	for kmh in [30, 60, 100]:
		t.clear_around(car.global_position, 1e6)
		car.freeze = true
		car.place(MapData.spawn_transform(3))
		t._fill = 20
		await _wait(120)
		var target: TrafficCar = _moving_car(10.0)
		if target == null:
			continue
		car.freeze = false
		target.accel = 0.0
		var f := target.global_basis.z
		car.place(Transform3D(target.global_basis, target.global_position - f * 9.0 + Vector3.UP * 0.1))
		car.linear_velocity = f * (target.speed + kmh / 3.6)
		var v0 := car.linear_velocity.length()
		var peak := 0.0
		for k in 180:
			await get_tree().physics_frame
			if is_instance_valid(target):
				peak = maxf(peak, target.linear_velocity.length() if target.loose else 0.0)
		res.rams.append({closing_kmh = kmh, knocked = is_instance_valid(target) and target.loose, target_kmh = roundi(peak * 3.6), player_before = roundi(v0 * 3.6), player_y = snappedf(car.global_position.y, 0.1), upright = snappedf(car.global_basis.y.y, 0.01)})
	out.meet = res


func _ahead(c: TrafficCar, d: float) -> Vector3:
	var prev := c.global_position
	for i in range(c.at + 1, c.pts.size()):
		var l := prev.distance_to(c.pts[i])
		if l >= d:
			return prev.lerp(c.pts[i], d / l)
		d -= l
		prev = c.pts[i]
	return prev


func _moving_car(min_kmh: float) -> TrafficCar:
	var best: TrafficCar = null
	for c in t.cars:
		if not c.loose and c.speed * 3.6 > min_kmh * 0.7 and (best == null or c.speed > best.speed):
			best = c
	return best


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _xz(p: Vector3) -> Array:
	return [roundi(p.x), roundi(p.z)]
