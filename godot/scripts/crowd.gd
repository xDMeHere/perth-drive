class_name Crowd
extends Node3D
## Pedestrians on the footpaths around the player. They walk, chat, cross the road, jump out of the way, run from
## danger, film crashes, and can be knocked over. Ones left far behind are moved ahead, out of sight.

@export var people_count := 46
@export var nearest_spawn := 45.0
@export var farthest_spawn := 130.0
@export var remove_beyond := 165.0

const HELLO := ["G'day!", "How ya going?", "Hey there.", "Lovely day for it.", "Morning!", "Can I help you?", "You lost, mate?", "Nice car, that."]
const CROSS := ["Oi, watch it!", "Mate, slow down!", "Are you serious?!", "Hey! Footpath!", "Look where you're going!"]
const FEAR := ["Run!", "Somebody call triple zero!", "Get out of the way!", "He's lost it!"]

class Ped:
	var who: Person
	var key := 0              # piece of footpath: from << 24 | to
	var along := 0.0
	var side := 0.0           # a little left or right of the middle, so they do not queue up
	var pace := 1.35
	var mood := "walk"        # walk, stand, cross, dodge, flee, watch, down, talk
	var time := 0.0
	var speed := 0.0
	var aim := Vector3.ZERO   # flee and dodge direction, or the point they are crossing to
	var face := Vector3.ZERO
	var friend: Ped
	var body: RigidBody3D     # while knocked over
	var hurt := 0.0
	var ground := 0.0
	var tick := 0
	var nervous := 0.0
	var number := 0

signal knocked(ped: Ped, kmh: float)
## A friend's car did it.
signal knocked_by(peer: int, kmh: float)

var focus: Node3D
var car: PerthCar
var hero: Walker
var traffic: Traffic
var people: Array[Ped] = []
var company: Array[Node3D] = []   # every player sharing these people; empty when alone
var greeted: Ped
var enabled := true
var stats := {spawned = 0, knocked = 0, dodged = 0, fled = 0, crossed = 0, usec = 0}

var _rng := RandomNumberGenerator.new()
var _tick := 0
var _fill := 30


func _ready() -> void:
	_rng.randomize()


func seed_with(n: int) -> void:
	_rng.seed = n


func refill() -> void:
	for p in people.duplicate():
		_remove(p)
	_fill = 30


func set_enabled(on: bool) -> void:
	enabled = on
	if on:
		_fill = 30
	else:
		for p in people.duplicate():
			_remove(p)


func _remove(p: Ped) -> void:
	people.erase(p)
	if p.friend:
		p.friend.friend = null
		p.friend = null
	if p.body:
		p.body.queue_free()
	else:
		p.who.queue_free()


# ---------------------------------------------------------------- footpaths

func _spot(p: Ped) -> Vector3:
	var a := MapData.nodes[MapData.key_from(p.key)]
	var b := MapData.nodes[MapData.key_to(p.key)]
	var d := b - a
	var l := maxf(d.length(), 0.01)
	var left := Vector3(d.z, 0, -d.x).normalized()
	var off: float = MapData.extra.walk[p.key]
	# Round the corners: near each end, lean towards the next piece's offset direction.
	var nx: int = MapData.extra.walk_next[p.key]
	var q := a.lerp(b, clampf(p.along / l, 0.0, 1.0))
	if nx >= 0:
		var e := MapData.nodes[nx] - b
		var left2 := Vector3(e.z, 0, -e.x).normalized()
		var w := clampf((p.along - l + 3.0) / 3.0, 0.0, 1.0) * 0.5
		left = left.lerp(left2, w)
	return q + left * (off + p.side)


func _next_piece(p: Ped) -> bool:
	var b := MapData.key_to(p.key)
	var nx: int = MapData.extra.walk_next[p.key]
	if nx >= 0 and MapData.extra.walk.has(MapData.edge_key(b, nx)):
		p.key = MapData.edge_key(b, nx)
		p.along = 0.0
		return true
	return false


func _length(key: int) -> float:
	return MapData.nodes[MapData.key_from(key)].distance_to(MapData.nodes[MapData.key_to(key)])


func _closest(p: Vector3) -> float:
	var d := p.distance_to(focus.global_position)
	for n in company:
		if is_instance_valid(n):
			d = minf(d, p.distance_to(n.global_position))
	return d


func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3.UP)


func _floor_at(p: Vector3) -> Variant:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.8, p - Vector3.UP * 3.0, 1))
	return hit.position.y if hit else null


func _in_wall(p: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p + Vector3.UP
	q.collision_mask = 2
	return not get_world_3d().direct_space_state.intersect_point(q, 1).is_empty()


func _spawn() -> void:
	var near := 8.0 if _fill > 0 else nearest_spawn
	var focus: Node3D = company[_rng.randi() % company.size()] if company else focus
	for attempt in 8:
		var ang := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(near * near, farthest_spawn * farthest_spawn))
		var c := focus.global_position + Vector3(cos(ang) * r, 0, sin(ang) * r)
		var list: PackedInt64Array = MapData.extra.walk_cells.get(Vector2i(floori(c.x / 40.0), floori(c.z / 40.0)), PackedInt64Array())
		if list.is_empty():
			continue
		var p := Ped.new()
		p.key = list[_rng.randi() % list.size()]
		var w: Dictionary = MapData.ways[MapData.edge_way.get(p.key, 0)] if MapData.edge_way.has(p.key) else {}
		p.along = _rng.randf() * _length(p.key)
		p.side = _rng.randf_range(-0.45, 0.55)
		var at := _spot(p)
		if _fill <= 0 and (_seen(at) and at.distance_to(self.focus.global_position) < 110.0 or company.size() > 1 and _closest(at) < nearest_spawn):
			continue
		var y: Variant = _floor_at(at)
		if y == null or absf(y - at.y) > 1.2 or y < 0.1:
			continue
		at.y = y
		if _in_wall(at):
			continue
		var pair := _rng.randf() < 0.16 and not _in_wall(at + Vector3(0.9, 0, 0))
		_add(p, at)
		if pair and people.size() < people_count:
			var q := Ped.new()
			q.key = p.key
			q.along = p.along
			q.side = p.side
			_add(q, at + Vector3(0.9, 0, 0))
			for k in [[p, q], [q, p]]:
				k[0].friend = k[1]
				k[0].mood = "talk"
				k[0].time = _rng.randf_range(20, 70)
			p.face = Vector3.RIGHT
			q.face = Vector3.LEFT
		return


func _add(p: Ped, at: Vector3) -> void:
	p.pace = _rng.randf_range(1.15, 1.65)
	p.tick = _rng.randi() % 4
	p.nervous = _rng.randf()
	p.ground = at.y
	p.who = Person.new()
	p.who.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p.who)
	p.number = stats.spawned
	var look := RandomNumberGenerator.new()
	look.seed = _rng.randi() % 1000000
	p.who.setup(look)
	p.who.global_position = at
	var d := MapData.nodes[MapData.key_to(p.key)] - MapData.nodes[MapData.key_from(p.key)]
	p.who.rotation.y = atan2(d.x, d.z)
	people.append(p)
	stats.spawned += 1


# ---------------------------------------------------------------- every frame

func _physics_process(delta: float) -> void:
	if not enabled or focus == null:
		return
	_tick += 1
	if _fill > 0:
		_fill -= 1
		for i in 3:
			if people.size() < people_count:
				_spawn()
	elif people.size() < people_count and _tick % 10 == 0:
		_spawn()


func _process(delta: float) -> void:
	if not enabled or focus == null:
		return
	delta = minf(delta, 0.1)
	var start := Time.get_ticks_usec()
	var gone := []
	for p in people:
		var at := p.body.global_position if p.body else p.who.global_position
		var d := _closest(at)
		if d > remove_beyond or at.y < -3.0 or (_tick + p.number) % 90 == 0 and p.mood == "walk" and d > 12.0 and _in_wall(at):
			gone.append(p)
			continue
		_live(p, delta, at)
	for p in gone:
		_remove(p)
	stats.usec += Time.get_ticks_usec() - start


func _live(p: Ped, delta: float, at: Vector3) -> void:
	p.time -= delta
	if p.mood == "down":
		_lie(p, delta)
		return
	_watch_cars(p, at)
	if p.mood == "down":
		return
	var want := 0.0
	var go := Vector3.ZERO
	match p.mood:
		"walk":
			want = p.pace
			p.along += p.speed * delta
			var l := _length(p.key)
			if p.along > l:
				var extra := p.along - l
				if not _next_piece(p):
					p.key = MapData.edge_key(MapData.key_to(p.key), MapData.key_from(p.key)) if MapData.extra.walk.has(MapData.edge_key(MapData.key_to(p.key), MapData.key_from(p.key))) else p.key
					p.along = 0.0
				else:
					p.along = extra
				if _rng.randf() < 0.05:
					_try_cross(p, at)
				elif _rng.randf() < 0.012:
					p.mood = "stand"
					p.time = _rng.randf_range(3, 9)
			if p.mood == "walk":
				go = _spot(p) - at
				go.y = 0
				if go.length() > 1.2:
					want = p.pace * 1.35  # catch up with the path
					p.along -= p.speed * delta * 0.8
		"cross":
			want = 1.9
			go = p.aim - at
			go.y = 0
			if go.length() < 0.4:
				p.mood = "walk"
				stats.crossed += 1
		"dodge", "flee":
			want = 5.4 if p.mood == "flee" else 5.0
			go = p.aim
			if p.time <= 0.0:
				p.who.action = ""
				_rejoin(p, at)
		"talk":
			p.who.action = "talk" if fposmod(p.time, 7.0) > 3.5 == (p.face.x > 0.0) else ""
			if p.friend == null or p.time <= 0.0:
				p.who.action = ""
				p.friend = null
				p.mood = "walk"
		"stand", "watch", "greet":
			if p.time <= 0.0:
				p.who.action = ""
				_rejoin(p, at)
	p.speed = move_toward(p.speed, want, delta * (9.0 if want > 3.0 else 3.5))
	var moved := 0.0
	if go.length() > 0.02 and p.speed > 0.02:
		var dir := go.normalized()
		var step := minf(p.speed * delta, go.length() if p.mood in ["walk", "cross"] else INF)
		if p.mood in ["dodge", "flee"] and (_tick + p.tick) % 5 == 0 and _blocked(at, dir):
			p.aim = dir.rotated(Vector3.UP, (1.0 if p.nervous > 0.5 else -1.0) * 1.1)
			step = 0.0
		at += dir * step
		moved = step / maxf(delta, 0.0001)
		p.face = dir
	if (_tick + p.tick) % 4 == 0 or absf(p.ground - at.y) > 0.5:
		var y: Variant = _floor_at(at)
		if y != null:
			p.ground = y
	at.y = lerpf(at.y, p.ground, 1.0 - exp(-14.0 * delta))
	p.who.global_position = at
	if p.face:
		p.who.rotation.y = lerp_angle(p.who.rotation.y, atan2(p.face.x, p.face.z), 1.0 - exp(-8.0 * delta))
	# People far away are animated less often.
	var d := at.distance_to(focus.global_position)
	if d < 45.0 or (_tick + p.tick) % 3 == 0:
		p.who.animate(delta if d < 45.0 else delta * 3.0, minf(moved, p.speed + 0.2))


func _blocked(at: Vector3, dir: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.UP * 0.8 + dir * 1.3, 2)).is_empty()


## Back to the nearest footpath.
func _rejoin(p: Ped, at: Vector3) -> void:
	p.mood = "walk"
	var best := INF
	var c := Vector2i(floori(at.x / 40.0), floori(at.z / 40.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for k in MapData.extra.walk_cells.get(c + Vector2i(dx, dz), PackedInt64Array()):
				var a := MapData.nodes[MapData.key_from(k)]
				var b := MapData.nodes[MapData.key_to(k)]
				var q := Geometry3D.get_closest_point_to_segment(at, a, b)
				var left := Vector3((b - a).z, 0, -(b - a).x).normalized()
				var d: float = (q + left * float(MapData.extra.walk[k])).distance_to(at)
				if d < best:
					best = d
					p.key = k
					p.along = a.distance_to(q)


func _try_cross(p: Ped, at: Vector3) -> void:
	var back := MapData.edge_key(MapData.key_to(p.key), MapData.key_from(p.key))
	if not MapData.extra.walk.has(back) or MapData.extra.walk[p.key] < 1.0 or not MapData.edge_way.has(p.key) and not MapData.edge_way.has(back):
		return
	var w: Dictionary = MapData.ways[MapData.edge_way.get(p.key, MapData.edge_way.get(back, 0))]
	if w.cls in ["motorway", "trunk", "primary"] or w.width > 15.0 or w.bridge:
		return
	if traffic:
		for c in traffic.cars:
			if c.speed > 2.0 and c.global_position.distance_to(at) < 32.0:
				return
	if car.linear_velocity.length() > 3.0 and car.global_position.distance_to(at) < 60.0:
		return
	p.key = back
	p.along = _length(back)
	p.aim = _spot(p)
	p.along = clampf(_length(back) - 0.2, 0.0, INF)
	p.mood = "cross"


# ---------------------------------------------------------------- reactions

func _watch_cars(p: Ped, at: Vector3) -> void:
	var movers := [car]
	if (_tick + p.tick) % 2 == 0:
		movers = movers + _extra_cars()
	for m in movers:
		var v: Vector3 = Traffic.velocity_of(m)
		var kmh := v.length() * 3.6
		var off: Vector3 = at - m.global_position
		if off.length() > 45.0 or absf(off.y) > 3.0:
			continue
		if kmh > 4.0:
			var local: Vector3 = m.global_transform.affine_inverse() * (at + Vector3.UP * 0.5)
			if absf(local.x) < 1.15 and absf(local.z) < 2.4 and kmh > 7.0:
				_knock(p, v, m == car)
				if m is RemoteCar and m.peer:
					knocked_by.emit(m.peer, kmh)
				return
			var dir := v.normalized()
			var ahead := off.dot(dir)
			var wide := (off - dir * ahead)
			wide.y = 0
			var seconds := ahead / v.length()
			# About to be hit: jump to the nearer side. Some notice later than others.
			if ahead > 0.0 and seconds < 0.3 + p.nervous * 1.1 and wide.length() < 2.3 and kmh > 12.0 and p.mood != "dodge":
				var away := wide.normalized() if wide.length() > 0.2 else Vector3(dir.z, 0, -dir.x)
				_leave_friend(p)
				p.who.action = ""
				p.mood = "dodge"
				p.time = 0.9
				p.aim = (away * 1.0 + dir * 0.15).normalized()
				p.speed = maxf(p.speed, 3.0)
				stats.dodged += 1
				if p.nervous > 0.4 and m == car:
					p.who.say(CROSS[_rng.randi() % CROSS.size()])
				return


var others: Callable = func() -> Array: return []
func _extra_cars() -> Array:
	return others.call()


func _leave_friend(p: Ped) -> void:
	if p.friend:
		p.friend.friend = null
		p.friend = null


## Something frightening happened here: some run, some film, some crouch.
func alarm(at: Vector3, radius := 32.0, line := true) -> void:
	for p in people:
		var q := p.who.global_position
		if p.mood in ["down", "dodge"] or q.distance_to(at) > radius:
			continue
		_leave_friend(p)
		var away := q - at
		away.y = 0
		if p.nervous > 0.38 or away.length() < 6.0:
			p.mood = "flee"
			p.who.action = ""
			p.time = _rng.randf_range(4.0, 8.0)
			p.aim = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) if away.length() > 0.1 else Vector3.RIGHT
			stats.fled += 1
			if line and _rng.randf() < 0.3:
				p.who.say(FEAR[_rng.randi() % FEAR.size()])
		else:
			p.mood = "watch"
			p.who.action = "film" if p.nervous < 0.25 else "cower"
			p.time = _rng.randf_range(5.0, 10.0)
			p.face = -away


## The player sounded the horn.
func horn(at: Vector3, dir: Vector3) -> void:
	for p in people:
		var off := p.who.global_position - at
		if off.length() < 22.0 and p.mood in ["walk", "stand", "cross", "talk"] and off.dot(dir) > 0.0:
			var wide := off - dir * off.dot(dir)
			if wide.length() < 4.0:
				_leave_friend(p)
				p.mood = "dodge"
				p.time = 0.8
				p.aim = wide.normalized() if wide.length() > 0.1 else Vector3(dir.z, 0, -dir.x)
			elif p.nervous > 0.5 and p.mood != "cross":
				p.mood = "watch"
				p.time = 2.0
				p.face = -off


## The player on foot says hello to whoever is closest. Returns true if somebody answered.
func greet(from: Vector3) -> bool:
	var best: Ped = null
	for p in people:
		if p.mood in ["walk", "stand", "talk", "watch"] and p.who.global_position.distance_to(from) < 3.2 and (best == null or p.who.global_position.distance_to(from) < best.who.global_position.distance_to(from)):
			best = p
	if best == null:
		return false
	greeted = best
	_leave_friend(best)
	best.mood = "greet"
	best.time = 3.0
	best.face = from - best.who.global_position
	best.face.y = 0
	best.who.action = "wave" if _rng.randf() < 0.5 else "talk"
	best.who.say(HELLO[_rng.randi() % HELLO.size()])
	return true


func _knock(p: Ped, v: Vector3, by_player: bool) -> void:
	var kmh := v.length() * 3.6
	_leave_friend(p)
	var b := RigidBody3D.new()
	b.collision_layer = 0
	b.collision_mask = 3
	b.mass = 75.0
	b.angular_damp = 2.2
	b.linear_damp = 0.25
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.friction = 0.9
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	cs.shape.radius = 0.2
	cs.shape.height = 1.6
	b.add_child(cs)
	add_child(b)
	b.global_transform = Transform3D(p.who.global_basis, p.who.global_position + Vector3.UP * 0.95)
	p.who.reparent(b)
	p.who.position = Vector3(0, -0.9, 0)
	b.linear_velocity = v * 0.72 + Vector3.UP * clampf(v.length() * 0.16, 0.8, 4.0)
	b.angular_velocity = Vector3.UP.cross(v.normalized()) * clampf(v.length() * 0.42, 1.5, 6.5)
	b.reset_physics_interpolation()
	p.body = b
	p.mood = "down"
	p.who.action = "down"
	p.hurt = kmh
	p.time = 3.5 if kmh < 45.0 else 25.0
	stats.knocked += 1
	if by_player:
		knocked.emit(p, kmh)
	alarm(b.global_position, 30.0)


func _lie(p: Ped, delta: float) -> void:
	p.who.animate(delta, 0.0)
	if p.time < 0.0 and p.body.linear_velocity.length() < 0.6 and p.hurt < 45.0:
		# Gets up, and gets away from there.
		var at := p.body.global_position
		var y: Variant = _floor_at(at)
		p.ground = y if y != null else at.y - 0.3
		p.who.reparent(self)
		p.body.queue_free()
		p.body = null
		p.who.global_transform = Transform3D(Basis(Vector3.UP, p.who.global_rotation.y), Vector3(at.x, p.ground, at.z))
		p.who.action = ""
		p.mood = "flee"
		p.time = 5.0
		p.speed = 0.5
		p.aim = at - car.global_position
		p.aim.y = 0
		p.aim = p.aim.normalized()
		p.who.say(CROSS[_rng.randi() % CROSS.size()])


## People standing on or crossing a road, for the traffic to stop for.
func on_road() -> Array:
	var out := []
	for p in people:
		if p.mood in ["cross", "dodge", "flee"]:
			out.append(p.who.global_position)
		elif p.mood == "down":
			out.append(p.body.global_position)
	return out
