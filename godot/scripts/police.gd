class_name Police
extends Node3D
## Wanted level, pursuit cars and officers on foot.
## Crimes seen by police count at once. Otherwise a witness has to call them in. Stay out of sight to lose them.

signal busted
signal message(text: String)
## A small offence, settled with an on-the-spot fine.
signal ticket(text: String, amount: int)

const MAX_STARS := 5
const ARREST_SECONDS := 1.6

var car: PerthCar
var hero: Walker
var on_foot := false
var surrendering := false
var traffic: Traffic
var crowd: Crowd
var enabled := true
var tickets := false           # career: a first small offence costs money, the next one soon after brings a chase
var _warned := 0.0
## Bystanders and patrol cars that a friend's computer is running.
var more_people: Callable = func() -> Array: return []
var more_cars: Callable = func() -> Array: return []

var stars := 0
var heat := 0.0             # builds up with crimes; whole numbers are stars
var seen := false
var lost := 0.0             # seconds since anyone saw the player
var arrest := 0.0           # 0 to 1
var last_seen := Vector3.ZERO
var units: Array[PoliceCar] = []
var stats := {crimes = 0, reported = 0, spawned = 0, officers = 0, escapes = 0, arrests = 0}

var _leaving: Array = []    # [seconds left, car]
var _calls: Array = []      # [seconds left, weight, place, text]
var _rng := RandomNumberGenerator.new()
var _timer := 0.0
var _spawn_wait := 0.0
var _speeding := 0.0
var _fine := 0
var _caught := false


func _ready() -> void:
	_rng.randomize()


func player_position() -> Vector3:
	return hero.global_position if on_foot else car.global_position


func player_velocity() -> Vector3:
	return hero.velocity if on_foot else car.linear_velocity


func fine() -> int:
	return _fine


func blips() -> Array:
	var out := []
	if stars > 0:
		for u in units:
			out.append(u.global_position)
			if u.officer:
				out.append(u.officer.global_position)
	return out


func seconds_to_escape() -> float:
	return 9.0 + stars * 4.0


## Something illegal happened at `place`. weight 1.0 is one star.
func crime(text: String, weight: float, place: Vector3) -> void:
	if not enabled:
		return
	stats.crimes += 1
	if _police_see(place):
		_report(text, weight)
		return
	if stars > 0 and seen:
		_report(text, weight)
		return
	for p in crowd.people:
		if p.mood != "down" and p.who.global_position.distance_to(place) < 50.0:
			_calls.append([_rng.randf_range(2.0, 4.5), weight, place, text])
			if p.mood in ["walk", "watch", "stand"]:
				p.who.say("I'm calling the police!")
			return
	for q: Vector3 in more_people.call():
		if q.distance_to(place) < 50.0:
			_calls.append([_rng.randf_range(2.0, 4.5), weight, place, text])
			return


func _report(text: String, weight: float) -> void:
	stats.reported += 1
	heat = minf(maxf(heat, float(stars)) + weight, MAX_STARS)
	_fine += int(weight * 350)
	var was := stars
	stars = clampi(ceili(heat - 0.01), 1, MAX_STARS)
	last_seen = player_position()
	lost = 0.0
	if stars > was:
		message.emit(text)
	if was == 0:
		_answer()


func clear() -> void:
	_caught = false
	stars = 0
	heat = 0.0
	arrest = 0.0
	lost = 0.0
	_fine = 0
	_calls.clear()
	for u in units.duplicate():
		_dismiss(u)


func _dismiss(u: PoliceCar) -> void:
	units.erase(u)
	if u.officer:
		u.officer.queue_free()
	u.queue_free()


func _line(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 3)).is_empty()


func _police_see(place: Vector3) -> bool:
	var p := place + Vector3.UP * 1.2
	for u in units:
		if u.global_position.distance_to(p) < 110.0 and _line(u.global_position + Vector3.UP * 1.6, p):
			return true
		if u.officer and u.officer.global_position.distance_to(p) < 70.0 and _line(u.officer.global_position + Vector3.UP * 1.6, p):
			return true
	for c in traffic.cars + more_cars.call():
		if c.patrol and c.global_position.distance_to(p) < 75.0 and _line(c.global_position + Vector3.UP * 1.6, p):
			return true
	return false


## The nearest patrol car in the traffic turns its lights on and joins in.
func _answer() -> void:
	var at := player_position()
	for c in traffic.cars.duplicate():
		if c.patrol and not c.loose and c.global_position.distance_to(at) < 260.0:
			var t: Transform3D = c.global_transform
			var v: float = c.speed
			traffic._remove(c)
			c.visible = false
			var u := _unit(t.translated(Vector3.UP * 0.15))
			u.linear_velocity = t.basis.z * v
			return


func _unit(t: Transform3D) -> PoliceCar:
	var u: PoliceCar = preload("res://scenes/police_car.tscn").instantiate()
	add_child(u)
	u.place(t)
	u.chasing = true
	u.target = last_seen
	units.append(u)
	stats.spawned += 1
	return u


func _spawn_unit() -> void:
	var at := player_position()
	var ahead := player_velocity()
	for attempt in 14:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(130.0, 240.0)
		var p := at + Vector3(cos(ang) * r, 0, sin(ang) * r)
		if ahead.length() > 15.0 and _rng.randf() < 0.6:
			p = at + ahead.normalized().rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7)) * r
		var road := MapData.nearest_road(p, 1, false, true)
		if road.is_empty() or road.distance > 40.0 or road.cls == "service":
			continue
		var q: Vector3 = road.point
		var cam := get_viewport().get_camera_3d()
		if cam and cam.is_position_in_frustum(q) and q.distance_to(at) < 200.0 and _line(cam.global_position, q + Vector3.UP * 1.5):
			continue
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.0, q - Vector3.UP * 3.0, 1))
		if not hit:
			continue
		var d: Vector3 = road.direction
		if d.dot(at - q) < 0.0:
			d = -d
		q = hit.position + Vector3(d.z, 0, -d.x).normalized() * minf(road.width * 0.25, 2.5)
		traffic.clear_around(q, 9.0)
		var u := _unit(MapData.facing(q, d))
		# Close as the crow flies can be a long way round by road: try somewhere else.
		if attempt < 11 and u.way_to_go() > 650.0:
			units.erase(u)
			u.queue_free()
			stats.spawned -= 1
			continue
		return


func _physics_process(delta: float) -> void:
	if car == null or not enabled:
		return
	for k in _calls.duplicate():
		k[0] -= delta
		if k[0] <= 0.0:
			_calls.erase(k)
			_report(k[3] + " reported", k[1])
			last_seen = k[2]
	for k in _leaving.duplicate():
		k[0] -= delta
		if not units.has(k[1]) or k[1].chasing:
			_leaving.erase(k)
		elif k[0] <= 0.0:
			_leaving.erase(k)
			_dismiss(k[1])
	_warned -= delta
	_timer -= delta
	var at := player_position()
	if _timer <= 0.0:
		_timer = 0.2
		_speed_check(0.2)
		seen = stars > 0 and _look()
	if stars == 0 or _caught:
		return
	if seen:
		last_seen = at
		lost = 0.0
	else:
		# The search only runs at full speed once a car has reached the area.
		var searching := false
		for u in units:
			searching = searching or u.global_position.distance_to(last_seen) < 90.0
		lost += delta if searching else delta * 0.35
		if lost > seconds_to_escape():
			stats.escapes += 1
			message.emit("You lost them")
			_stand_down()
			return
	# Enough cars for the number of stars.
	_spawn_wait -= delta
	if units.size() < mini(stars, 5) and _spawn_wait <= 0.0:
		_spawn_wait = 2.2
		_spawn_unit()
	var closest := INF
	for u in units.duplicate():
		closest = minf(closest, _run(u, delta, at))
	# Arrest: an officer beside you while you are hardly moving.
	var slow := player_velocity().length() < (2.4 if on_foot else 1.6)
	if closest < (2.0 if on_foot else 4.2) and (slow or surrendering) or closest < 1.3 and on_foot:
		arrest += delta / (ARREST_SECONDS * (0.6 if surrendering else 1.0))
		if arrest >= 1.0:
			stats.arrests += 1
			_caught = true
			busted.emit()
	else:
		arrest = maxf(arrest - delta * 0.7, 0.0)


func _small(text: String, weight: float, at: Vector3, amount: int) -> void:
	if tickets and _warned <= 0.0:
		_warned = 75.0
		ticket.emit(text, amount)
	else:
		crime(text, weight, at)


## Only counts if a patrol car is watching.
func ran_red(at: Vector3) -> void:
	if stars == 0 and _police_see(at):
		_small("Ran a red light", 0.8, at, 90)


func _look() -> bool:
	var p := player_position() + Vector3.UP * 1.2
	var any := false
	for u in units:
		u.sees = u.global_position.distance_to(p) < 130.0 and _line(u.global_position + Vector3.UP * 1.6, p)
		any = any or u.sees or (u.officer != null and u.officer.global_position.distance_to(p) < 70.0 and _line(u.officer.global_position + Vector3.UP * 1.6, p))
	return any


func _speed_check(dt: float) -> void:
	if on_foot or stars > 0:
		_speeding = 0.0
		return
	var kmh := car.linear_velocity.length() * 3.6
	if kmh < 60.0:
		_speeding = 0.0
		return
	var r := MapData.nearest_road(car.global_position, 1)
	if r.is_empty():
		return
	var w: Dictionary = MapData.ways[MapData.edge_way.get(MapData.edge_key(r.a, r.b), MapData.edge_way.get(MapData.edge_key(r.b, r.a), 0))]
	var limit: float = w.get("limit", 0.0)
	if limit < 20.0:
		limit = Traffic.LIMITS.get(w.cls, 50.0)
	_speeding = _speeding + dt if kmh > limit + 25.0 and _police_see(car.global_position) else 0.0
	if _speeding > 0.7:
		_speeding = 0.0
		_small("Speeding: %d in a %d zone" % [kmh, limit], 1.0, car.global_position, 120)


## Runs one police car and its officer. Returns how close its officer is to the player.
func _run(u: PoliceCar, delta: float, at: Vector3) -> float:
	var gap := u.global_position.distance_to(at)
	u.target = last_seen
	u.target_velocity = player_velocity() if seen else Vector3.ZERO
	u.unseen = 0.0 if u.sees or gap < 60.0 else u.unseen + delta
	u.check -= delta
	if u.check <= 0.0:
		u.check = 4.0
		var jammed := u.global_position.distance_to(u.was) < 5.0 and gap > 35.0 and not u.hold
		u.was = u.global_position
		var cam := get_viewport().get_camera_3d()
		if jammed and u.officer == null and not (cam and cam.is_position_in_frustum(u.global_position) and _line(cam.global_position, u.global_position + Vector3.UP * 1.2)):
			_dismiss(u)
			_spawn_wait = 0.0
			return INF
	if (gap > 480.0 or u.unseen > 14.0 and gap > 150.0 or u.global_position.y < -2.0) and u.officer == null:
		_dismiss(u)  # too far behind: another car takes over
		return INF
	var close := gap < 17.0 and player_velocity().length() < (7.0 if on_foot else 2.5)
	if u.officer == null:
		if seen and (close or on_foot and gap < 26.0) and absf(u.speed()) < 9.0:
			u.hold = true
		elif gap > 30.0 or not seen:
			u.hold = false
		if u.hold and absf(u.speed()) < 0.8 and seen:
			_step_out(u, at)
		return INF
	# The officer runs to the player, or back to the car if they drive away.
	var o := u.officer
	var d := o.global_position.distance_to(at)
	var back := not on_foot and (player_velocity().length() > 5.0 or d > 32.0) or d > 75.0 or (not seen and lost > 5.0)
	var goal := u.global_position + u.global_basis.x * 1.25 if back else at
	var to := goal - o.global_position
	to.y = 0
	if back and to.length() < 1.3:
		o.queue_free()
		u.officer = null
		u.hold = false
		return INF
	var pace := 5.9 if to.length() > 4.0 or on_foot and player_velocity().length() > 2.0 else 3.2
	var near := 1.15 if on_foot else 2.6
	o.turn_to = to
	if to.length() < near:
		o.goal = Vector3.ZERO
	else:
		o.goal = _steer_round(o, to.normalized()) * pace
	o.person.action = "aim" if not back and d < 9.0 and o.speed() < 1.0 and not surrendering else "point" if not back and o.speed() < 0.5 else ""
	if not back and d < 14.0 and not o.person.is_talking() and _rng.randf() < 0.012:
		o.person.say(["Police! Stop!", "Get on the ground!", "Hands where I can see them!", "Step out of the car!" if not on_foot else "Stop running!"][_rng.randi() % 4])
	return d


func _steer_round(o: Walker, dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := o.global_position + Vector3.UP * 0.7
	# Keep going round the same side until the way is clear, and change sides or jump if that gets nowhere.
	o.stuck = o.stuck + get_physics_process_delta_time() if o.speed() < 0.7 else maxf(o.stuck - 0.05, 0.0)
	if o.stuck > 0.8:
		o.stuck = 0.0
		o.side = -o.side
		if o.is_on_floor():
			o.velocity.y = 5.2
	for a in [0.0, 0.5, 1.0, 1.5, 2.1, -0.5, -1.0, -1.5, -2.1]:
		var e := dir.rotated(Vector3.UP, a * o.side)
		var q := PhysicsRayQueryParameters3D.create(from, from + e * 2.0, 6)
		if not on_foot:
			q.exclude = [car.get_rid()]
		if space.intersect_ray(q).is_empty():
			return e
	return dir


func _step_out(u: PoliceCar, at: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	for side in [1.0, -1.0]:
		var p: Vector3 = u.global_position + u.global_basis.x * 1.45 * side + Vector3.UP * 0.3
		if not _line(u.global_position + Vector3.UP * 0.8, p + Vector3.UP * 0.5):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP, p - Vector3.UP * 2.0, 1))
		if hit:
			var o := Walker.new()
			add_child(o)
			o.setup(_rng, true)
			o.place(hit.position + Vector3.UP * 0.05, at - u.global_position)
			o.person.say("Police! Stop right there!")
			u.officer = o
			stats.officers += 1
			return
	u.hold = false


func _stand_down() -> void:
	stars = 0
	heat = 0.0
	_fine = 0
	arrest = 0.0
	seen = false
	for u in units.duplicate():
		# Cars you can see stay a moment as ordinary parked cars; the rest go.
		u.chasing = false
		u.sees = false
		if u.officer:
			u.officer.queue_free()
			u.officer = null
		_leaving.append([6.0, u])
