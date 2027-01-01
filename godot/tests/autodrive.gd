extends Node3D
## Self-driving check using the real car physics. Run from the project folder:
## Godot --headless --path godot --fixed-fps 60 res://tests/autodrive.tscn -- cars=12 routes=60 secs=60 seed=7
## "blocked" = stopped for 3 s (it reverses and tries again); "stuck" = three failed recoveries.

const CarScene := preload("res://scenes/car.tscn")

var opt := {cars = 12, routes = 60, secs = 60, seed = 7, x = 0, z = 0, reach = 0}
var rng := RandomNumberGenerator.new()
var runs: Array = []
var started := 0
var out := {routes = 0, km = 0.0, blocked = [], stuck = [], fell = [], flipped = [], dead_ends = 0, steps = 0, airborne = 0, top_kmh = 0.0}
var starts: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and opt.has(kv[0]):
			opt[kv[0]] = int(kv[1])
	rng.seed = opt.seed
	add_child(load("res://map/perth_collision.glb").instantiate())
	starts = MapData.links.keys()
	if opt.reach:  # only around x,z, with the suburb tiles there
		var s := Streamer.new()
		add_child(s)
		s.set_process(false)
		var c := Vector3(opt.x, 0, opt.z)
		s.load_now(c, opt.reach + 300.0)
		starts = starts.filter(func(n: int) -> bool: return _flat(MapData.nodes[n] - c).length() < opt.reach)
	for i in opt.cars:
		var car: PerthCar = CarScene.instantiate()
		car.player_controlled = false
		car.collision_mask = 3
		car.collision_layer = 0
		car.contact_monitor = true
		car.max_contacts_reported = 4
		add_child(car)
		var r := {car = car}
		runs.append(r)
		_begin(r)


func _begin(r: Dictionary) -> void:
	if started >= opt.routes:
		r.done = true
		r.car.process_mode = Node.PROCESS_MODE_DISABLED
		return
	started += 1
	var a: int = starts[rng.randi() % starts.size()]
	var b: int = MapData.links[a][0]
	r.merge({done = false, path = [a, b], at = 0, t = 0, slow = 0, rev = 0, tries = 0, flip = 0, end = false, last = MapData.nodes[a]}, true)
	r.car.place(MapData.facing(MapData.nodes[a], (MapData.nodes[b] - MapData.nodes[a]).normalized()))


func _finish(r: Dictionary) -> void:
	out.routes += 1
	_begin(r)


func _extend(r: Dictionary) -> void:
	var ahead := 0.0
	for i in range(r.at, r.path.size() - 1):
		ahead += MapData.nodes[r.path[i]].distance_to(MapData.nodes[r.path[i + 1]])
	while ahead < 60.0 and not r.end:
		var b: int = r.path[-1]
		var d := _flat(MapData.nodes[b] - MapData.nodes[r.path[-2]])
		var ok := []
		for n in MapData.links.get(b, []):
			if n != r.path[-2] and rad_to_deg(d.angle_to(_flat(MapData.nodes[n] - MapData.nodes[b]))) < 115.0:
				ok.append(n)
		if ok.is_empty():
			r.end = true
			break
		var n: int = ok[rng.randi() % ok.size()]
		ahead += MapData.nodes[b].distance_to(MapData.nodes[n])
		r.path.append(n)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _physics_process(_delta: float) -> void:
	var busy := false
	for r in runs:
		if not r.done:
			busy = true
			_drive(r)
	if not busy:
		var s: Dictionary = out.duplicate()
		s.km = snappedf(out.km, 0.1)
		s.airborne_pct = snappedf(100.0 * out.airborne / maxi(out.steps, 1), 0.01)
		print("AUTODRIVE ", JSON.stringify(s))
		get_tree().quit()
		set_physics_process(false)


func _where(p: Vector3) -> Array:
	var n := MapData.nearest_road(p, 1, true)
	return [roundi(p.x), snappedf(p.y, 0.1), roundi(p.z), n.get("name", "")]


func _touching(car: PerthCar) -> Array:
	var names := []
	var st := PhysicsServer3D.body_get_direct_state(car.get_rid())
	for i in st.get_contact_count():
		var n := st.get_contact_local_normal(i)
		names.append("%s n=(%.2f,%.2f,%.2f) up=%.2f" % [st.get_contact_collider_object(i).name, n.x, n.y, n.z, st.get_contact_local_position(i).y - car.global_position.y])
	return names


func _drive(r: Dictionary) -> void:
	var car: PerthCar = r.car
	var p := car.global_position
	if opt.reach and Vector2(p.x - opt.x, p.z - opt.z).length() > opt.reach + 200:
		_finish(r)
		return
	_extend(r)
	while r.at < r.path.size() - 2:
		var a := _flat(MapData.nodes[r.path[r.at]])
		var b := _flat(MapData.nodes[r.path[r.at + 1]])
		if (_flat(p) - b).dot(b - a) < 0.0:
			break
		r.at += 1
	# Look along the path for the steering target and the safe speed.
	var v := car.speed()
	var look := clampf(3.5 + 0.45 * v, 4.5, 14.0)
	var prev := Geometry2D.get_closest_point_to_segment(_flat(p), _flat(MapData.nodes[r.path[r.at]]), _flat(MapData.nodes[r.path[r.at + 1]]))
	var s := 0.0
	var target := Vector2.INF
	var want := 16.0
	for i in range(r.at + 1, r.path.size()):
		var q := _flat(MapData.nodes[r.path[i]])
		var l := prev.distance_to(q)
		if target == Vector2.INF and s + l >= look:
			target = prev.lerp(q, (look - s) / l)
		s += l
		if i + 1 < r.path.size():
			var n := _flat(MapData.nodes[r.path[i + 1]])
			var ang := absf((q - prev).angle_to(n - q)) if l > 0.05 else 0.0
			if ang > 0.06:
				var radius := maxf(5.5, minf(l, q.distance_to(n)) / ang)
				want = minf(want, sqrt(3.5 * radius + 2.0 * 3.0 * maxf(s - 3.0, 0.0)))
		prev = q
		if s > 55.0:
			break
	if target == Vector2.INF:
		target = prev
	if r.end and s < 6.0:
		out.dead_ends += 1
		_finish(r)
		return
	var local := car.global_transform.affine_inverse() * Vector3(target.x, p.y, target.y)
	var angle := atan2(2.66 * 2.0 * local.x, maxf(local.x * local.x + local.z * local.z, 1.0))
	if local.z < 0.0:
		angle = signf(local.x) * 0.6
	var limit := minf(deg_to_rad(car.max_steer_deg), atan(2.66 * car.cornering / maxf(v * v, 0.1)))
	car.steer = clampf(-angle / limit, -1, 1)
	car.throttle = clampf((want - v) * 0.5, -0.7, 1.0)
	if r.rev > 0:
		r.rev -= 1
		car.throttle = -1.0
		car.steer = -car.steer
	# Bookkeeping
	out.steps += 1
	if car.wheels_on_ground() == 0:
		out.airborne += 1
	var moved: float = p.distance_to(r.last)
	r.last = p
	out.km += moved / 1000.0
	out.top_kmh = maxf(out.top_kmh, v * 3.6)
	r.t += 1
	if p.y < -1.2:
		out.fell.append(_where(p))
		_finish(r)
		return
	r.flip = r.flip + 1 if car.global_basis.y.y < 0.3 else 0
	if r.flip > 90:
		out.flipped.append(_where(p))
		_finish(r)
		return
	r.slow = r.slow + 1 if moved < 0.008 else 0
	if r.slow > 180:
		r.slow = 0
		r.tries += 1
		if r.tries > 3:
			out.stuck.append(_where(p))
			_finish(r)
			return
		out.blocked.append(_where(p) + _touching(car))
		r.rev = 120
	if r.t > opt.secs * 60:
		_finish(r)
