class_name Jobs
extends Node3D
## Paid work and races. offers() lists what is going; take() starts one; the rest runs itself and ends in finished.

signal changed
signal finished(won: bool, title: String, lines: Array)

const RACES := [
	{id = "river", name = "Riverside Run", from = Vector3(-1150, 47, 418), to = Vector3(610, 2, 359), rank = 0, prize = 700, rivals = 3},
	{id = "foreshore", name = "South Perth Dash", from = Vector3(656, 8, 2657), to = Vector3(1007, 10, 4734), rank = 0, prize = 800, rivals = 3},
	{id = "terrace", name = "Terrace Sprint", from = Vector3(-1150, 47, 418), to = Vector3(1500, 8, 0), rank = 1, prize = 1200, rivals = 3},
	{id = "boulevard", name = "Willetton Boulevards", from = Vector3(2913, 20, 10584), to = Vector3(2799, 10, 8062), rank = 1, prize = 1300, rivals = 3},
	{id = "curtin", name = "Bentley Back Roads", from = Vector3(4683, 12, 5704), to = Vector3(2244, 15, 3169), rank = 2, prize = 1900, rivals = 3},
	{id = "flyer", name = "Freeway Flyer (against the clock)", from = Vector3(-900, 5, 450), to = Vector3(-577, 24, 11882), rank = 2, prize = 2200, rivals = 0},
	{id = "crosstown", name = "City to Willetton", from = Vector3(73, 2, 61), to = Vector3(2913, 20, 10584), rank = 3, prize = 4200, rivals = 3},
]
const PARCELS := ["a box of warm meat pies", "a wedding cake", "three framed footy jumpers", "a very old telescope", "flat-pack shelves", "a crate of mangoes", "somebody's lost phone", "a surfboard repair kit", "legal papers", "two dozen lamingtons", "a cello", "a bag of pool chlorine", "a tray of seedlings", "a signed cricket bat"]
const RIDERS := ["Priya", "Tom", "Mei", "Jack", "Amira", "Luca", "Ruby", "Hassan", "Chloe", "Dev", "Isla", "Noah", "Grace", "Sione"]
const CHAT := ["Busy today?", "I'd take the freeway, but you're the driver.", "My cousin lives round here.", "Sun's got a bit of bite today.", "You follow the footy?", "I moved here for a year. That was nine years ago.", "Best coffee in Perth is just back there.", "No rush. Well, a little rush.", "They're always digging up this road.", "You drive this every day? Lucky."]
const ROUGH := ["Whoa, easy!", "My neck!", "Did you get this licence in a cereal box?", "I can walk from here, you know."]
const RIVALS := ["Macca", "Shaz", "Davo", "Kiri", "Bluey", "Jules"]
const NEAR := 9.0
const LANDMARKS := ["The Bell Tower", "Council House", "Central Park", "QV1", "State War Memorial obelisk", "Parmelia House", "Perth Convention Centre", "Spanda sculpture", "David Malcolm Justice Centre", "Brookfield Place (BHP)", "Wesfarmers House", "Mill Point Tower"]

var main: Node3D
var career: Career
var job := {}                # the running job, {} when free
var stage := ""              # fetch, carry, line_up, count, race, run
var target := Vector3.INF    # where the beacon is
var clock := 0.0             # time left, or time taken in a race
var limit := 0.0
var comfort := 100.0
var rivals: Array[Racer] = []
var position_now := 0
var gate := 0
var gates := PackedFloat32Array()
var line := ""               # what a passenger says
var places: Array = []       # [name, place] to find
var count := 0.0
var online_race := false
var results := []
var course := PackedVector3Array()
var course_dist := PackedFloat32Array()

var _rng := RandomNumberGenerator.new()
var _board: Array = []
var _board_at := Vector3.INF
var _board_time := 0.0
var _beacon := MeshInstance3D.new()
var _gate_posts: Array[MeshInstance3D] = []
var _rider: Person
var _health := 100.0
var _was := Vector3.ZERO
var _line_time := 0.0
var _talk := 20.0
var _hold := 0.0
var _here := 0
var _tries := 0
var _escapes := 0
var _find := 0.0
var _traffic_was := true
var _leg := 0.0


func _ready() -> void:
	_rng.randomize()
	_beacon.mesh = _pillar(5.0, 26.0, Color(1.0, 0.72, 0.15, 0.34))
	_beacon.visible = false
	add_child(_beacon)
	for i in 2:
		var g := MeshInstance3D.new()
		g.mesh = _pillar(0.35, 7.0, Color(0.2, 0.85, 1.0, 0.85))
		g.visible = false
		add_child(g)
		_gate_posts.append(g)
	for n: Node3D in [_beacon] + _gate_posts:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/map.json"))
	for l in d.landmarks:
		if l.name in LANDMARKS:
			places.append([l.name.trim_suffix(" obelisk").trim_suffix(" (BHP)"), Vector3(l.position[0], 0, l.position[2]), 110.0])
	for s in MapData.spawns:
		places.append([s.name, Vector3(s.position[0], 0, s.position[2]), 60.0])
	for s in MapData.suburbs:
		# Some suburb centres lie outside the map.
		if s[1] > -1500 and s[1] < 5400 and s[2] > -1200 and s[2] < 12300:
			places.append([s[0], Vector3(s[1], 0, s[2]), 260.0])


## A glowing upright tube, brightest at the ground.
func _pillar(r: float, h: float, c: Color) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.cap_top = false
	m.cap_bottom = false
	m.radial_segments = 40
	var s := ShaderMaterial.new()
	s.shader = preload("res://map/beacon.gdshader")
	s.set_shader_parameter("colour", c)
	m.material = s
	return m


# ---------------------------------------------------------------- what is on offer

## A spot on an ordinary street between near and far metres from p, or {}.
func _spot(p: Vector3, near: float, far: float) -> Dictionary:
	for i in 60:
		var a := _rng.randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(near, far)
		if q.x < -1400 or q.x > 5300 or q.z < -1150 or q.z > 12100:
			continue
		var r := MapData.nearest_road(q, 2, true, true)
		if r.is_empty() or r.cls not in ["residential", "tertiary", "secondary", "unclassified"] or r.distance > 90.0:
			continue
		# Only streets that traffic can drive into and out of again.
		if not main.traffic.routes.has(MapData.edge_key(r.a, r.b)):
			continue
		var at: Vector3 = r.point
		if Vector2(at.x - p.x, at.z - p.z).length() < near * 0.7:
			continue
		var d: Vector3 = r.direction
		var left := Vector3(d.z, 0, -d.x).normalized()
		return {at = at + left * r.width * (0.5 if r.oneway else 0.25), kerb = at + left * (r.width * 0.5 + 1.5), look = -left, name = "%d %s" % [_rng.randi_range(1, 140), r.name], area = MapData.suburb(at)}
	return {}


## The jobs going near the player. They stay the same for a few minutes, unless you drive far or finish one.
func offers() -> Array:
	var p: Vector3 = main.player().global_position
	if _board and _board_at.distance_to(p) < 1200.0 and Time.get_ticks_msec() * 0.001 - _board_time < 240.0:
		return _board
	_board = []
	_board_at = p
	_board_time = Time.get_ticks_msec() * 0.001
	var r := career.rank()
	var reach: float = [1800.0, 3000.0, 4500.0, 7000.0, 9000.0][r]
	for kind in ["parcel", "fare", "parcel", "fare", "express"]:
		var a := _spot(p, 120.0, 600.0)
		if a.is_empty():
			continue
		var b := _spot(a.at, 700.0, reach)
		if b.is_empty():
			continue
		var km: float = a.at.distance_to(b.at) * 1.35 / 1000.0
		var c: Dictionary = GarageCars.CARS[main.car.kind]
		var base := (90.0 + km * 85.0) * (1.0 + 0.3 * r)
		var j := {kind = kind, from = a, to = b, km = km, points = roundi(40.0 + km * 18.0)}
		if kind == "fare":
			j.who = RIDERS[_rng.randi() % RIDERS.size()]
			j.title = "Drive %s to %s" % [j.who, b.area]
			j.pay = roundi(base * c.ride)
		else:
			j.what = PARCELS[_rng.randi() % PARCELS.size()]
			j.title = ("EXPRESS: " if kind == "express" else "") + "Deliver %s to %s" % [j.what, b.area]
			j.pay = roundi(base * c.load * (1.6 if kind == "express" else 1.0))
		_board.append(j)
	var stars := clampi(2 + r - (1 if r < 2 else 0), 1, 4)
	_board.append({kind = "run", title = "Shake off the police (%d star%s)" % [stars, "" if stars == 1 else "s"], stars = stars, pay = 260 * stars, points = 45 * stars, km = 0.0})
	for q in RACES:
		_board.append({kind = "race", title = q.name, race = q, pay = q.prize, points = roundi(q.prize / 9.0), km = Vector2(q.from.x - q.to.x, q.from.z - q.to.z).length() * 1.3 / 1000.0, rank = q.rank})
	return _board


func refresh() -> void:
	_board = []


# ---------------------------------------------------------------- starting and ending

func take(j: Dictionary) -> void:
	if job or main.on_foot and j.kind != "race":
		return
	if j.get("rank", 0) > career.rank() and career.on:
		return
	job = j
	line = ""
	_tries = 0
	_hold = 0.0
	comfort = 100.0
	match j.kind:
		"race":
			_line_up(j.race)
		"run":
			stage = "run"
			clock = 0.0
			_escapes = main.police.stats.escapes
			main.police._report("The chase is on", float(j.stars))
			main.police.last_seen = main.car.global_position
		_:
			stage = "fetch"
			_go(j.from.at, j.from.name)
			if j.kind == "fare":
				_rider = _person(j.from, hash(j.who))
				_rider.action = "wave"
	changed.emit()


func _go(p: Vector3, called: String) -> void:
	target = p
	_beacon.visible = true
	_beacon.global_position = p + Vector3.UP * 12.0
	main.nav.stop()
	main.nav.go(p, called)


func _person(where: Dictionary, n: int) -> Person:
	var w := Person.new()
	var r := RandomNumberGenerator.new()
	r.seed = n
	add_child(w)
	w.setup(r)
	w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	w.look_at_from_position(where.kerb, where.kerb - where.look)
	_stand(w)
	return w


func _stand(w: Person) -> void:
	var p := w.global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p - Vector3.UP * 6.0, 1))
	if hit:
		w.global_position.y = hit.position.y


func quit_job(why := "Job cancelled") -> void:
	if job:
		_end(false, why, [])


func _end(won: bool, title: String, lines: Array) -> void:
	var was := job
	job = {}
	stage = ""
	target = Vector3.INF
	_beacon.visible = false
	for g in _gate_posts:
		g.visible = false
	if _rider:
		_rider.queue_free()
		_rider = null
	for r in rivals:
		r.queue_free()
	rivals = []
	if was.get("kind") == "race":
		main.closed_roads(false)
		main.pause_controls(false)
		online_race = false
	main.nav.stop()
	refresh()
	finished.emit(won, title, lines)
	changed.emit()


func _pay(money: int, points: int, why: String) -> void:
	career.data.jobs += 1
	career.earn(money, points, why)


# ---------------------------------------------------------------- running

func _physics_process(delta: float) -> void:
	_line_time -= delta
	if _line_time <= 0.0:
		line = ""
	_look_for_places(delta)
	if _rider and _rider.visible:
		_rider.animate(delta, 0.0)
	if job.is_empty():
		return
	match stage:
		"fetch":
			if _stopped_at(delta):
				_collect()
		"carry":
			_carry(delta)
		"count":
			count -= delta
			if count <= 0.0:
				_start_race()
		"race":
			_race(delta)
		"run":
			clock += delta
			if main.police.stats.escapes > _escapes:
				career.data.escapes += 1
				_pay(job.pay, job.points, "Got away")
				_end(true, "YOU GOT AWAY", ["Paid $%d" % job.get("pay", 0)])
			elif main.police.stars == 0 and not main._busted:
				_end(false, "CHASE OVER", ["They were called off. No pay."])


## Parked in the beacon for a moment.
func _stopped_at(delta: float) -> bool:
	var p: Vector3 = main.car.global_position
	if not main.on_foot and Vector2(p.x - target.x, p.z - target.z).length() < NEAR and main.car.linear_velocity.length() < 1.5:
		_hold += delta
	else:
		_hold = 0.0
	return _hold > 0.7


func _collect() -> void:
	_hold = 0.0
	stage = "carry"
	_health = main.damage.health
	comfort = 100.0
	_was = main.car.linear_velocity
	limit = 0.0
	clock = 0.0
	_talk = _rng.randf_range(9.0, 16.0)
	_leg = target.distance_to(job.to.at)
	if _rider:
		_rider.visible = false
		say("Hi! %s, please." % job.to.name)
	_go(job.to.at, "%s, %s" % [job.to.name, job.to.area])
	changed.emit()


func say(t: String) -> void:
	line = t
	_line_time = 4.5


func _carry(delta: float) -> void:
	# The time allowed comes from the sat nav's route, once it has one.
	if limit == 0.0:
		if main.nav.active:
			limit = main.nav.seconds_left * (1.15 if job.kind == "express" else 1.7) + (32.0 if job.kind == "express" else 60.0)
		elif not main.nav.busy:
			limit = _leg * 1.4 / 9.0 + 60.0
		clock = limit
		return
	clock -= delta
	var v: Vector3 = main.car.linear_velocity
	var pull := (v - _was).length() / maxf(delta, 0.001)
	_was = v
	if job.kind == "fare":
		if pull > 60.0:
			comfort -= 9.0
			say(ROUGH[_rng.randi() % ROUGH.size()])
		elif pull > 11.5:
			comfort -= delta * 4.0
		_talk -= delta
		if _talk < 0.0:
			_talk = _rng.randf_range(16.0, 30.0)
			if line == "":
				say(CHAT[_rng.randi() % CHAT.size()] if comfort > 45.0 else ROUGH[_rng.randi() % ROUGH.size()])
		comfort = maxf(comfort, 0.0)
		if comfort <= 0.0:
			_end(false, "%s GOT OUT" % job.who.to_upper(), ["Too rough. No fare."])
			return
	if job.kind != "fare" and clock <= 0.0:
		_end(false, "TOO LATE", ["They sent it with somebody else."])
		return
	if _stopped_at(delta):
		_deliver()


func _deliver() -> void:
	var lines := []
	var pay: int = job.pay
	lines.append("Pay  $%d" % pay)
	if job.kind == "fare":
		career.data.fares += 1
		var tip := roundi(pay * 0.45 * clampf((comfort - 40.0) / 60.0, 0.0, 1.0) * (1.0 if clock > 0.0 else 0.4))
		lines.append("Tip  $%d   (comfort %d%%%s)" % [tip, comfort, "" if clock > 0.0 else ", but slow"])
		pay += tip
		var w := _person(job.to, hash(job.who))
		w.say("Cheers, mate!" if comfort > 60.0 else "Never again.", 3.0)
		get_tree().create_timer(9.0).timeout.connect(w.queue_free)
	else:
		career.data.parcels += 1
		var broken := clampf((_health - main.damage.health) / 45.0, 0.0, 0.8)
		if broken > 0.02:
			lines.append("Damaged goods  -$%d" % roundi(pay * broken))
			pay -= roundi(pay * broken)
		if clock > limit * 0.35:
			var quick := roundi(pay * 0.25)
			lines.append("Early  $%d" % quick)
			pay += quick
	lines.append("Licence points  +%d" % job.points)
	_pay(pay, job.points, job.title)
	_end(true, "PAID $%d" % pay, lines)


# ---------------------------------------------------------------- races

## Puts everybody on the start line. In a shared game every friend runs this with the same race.
func _line_up(q: Dictionary, slot := 0) -> void:
	stage = "line_up"
	results = []
	gate = 0
	clock = 0.0
	main.closed_roads(true)
	main.start_at(q.from)
	main.pause_controls(true)
	main.nav.stop()
	main.nav.go(q.to, q.name)
	for i in 600:
		if main.nav.active and not main.nav.busy:
			break
		await get_tree().process_frame
		if stage != "line_up":
			return
	if not main.nav.active:
		_end(false, "RACE OFF", ["The road is closed."])
		return
	course = main.nav.route.duplicate()
	course_dist = Racer.measure(course)
	gates = PackedFloat32Array()
	var m := 260.0
	while m < course_dist[-1] - 130.0:
		gates.append(m)
		m += 260.0
	gates.append(course_dist[-1] - 14.0)
	var s := Racer.spot(course, course_dist, 4.0 + 9.0 * slot, 1.6 if slot % 2 == 0 else -1.2)
	main.car.place(MapData.facing(s[0], s[1]))
	main.camera.snap()
	_here = 0
	if not online_race:
		for i in q.rivals:
			_add_rival(i)
	stage = "count"
	count = 3.6
	_show_gate()
	changed.emit()


func _add_rival(i: int) -> void:
	var r := _racer()
	r.called = RIVALS[(i * 2 + hash(job.race.id)) % RIVALS.size()]
	r.path = course
	r.player = main.car
	r.dist = course_dist
	r.side = [1.5, -1.2, 1.5][i % 3]
	r.skill = [0.74, 0.86, 0.97][i % 3] * (0.92 + 0.035 * career.rank())
	add_child(r)
	# The same class of car as yours, so that it comes down to driving.
	var k: String = main.car.kind
	GarageCars.dress(r, k, [3, 4, 5][i % 3], {})
	r.top_speed_kmh = main.car.top_speed_kmh
	r.power_kw = main.car.power_kw * [0.93, 0.97, 1.0][i % 3]
	r.wheel_force = main.car.wheel_force
	r.cornering = main.car.cornering
	r.cornering_at_top_speed = main.car.cornering_at_top_speed
	r.others = func() -> Array: return rivals + [main.car]
	var s := Racer.spot(course, course_dist, 13.0 + 9.0 * i, r.side)
	r.place(MapData.facing(s[0], s[1]))
	rivals.append(r)


func _racer() -> Racer:
	var n: Node = load("res://scenes/car.tscn").instantiate()
	n.set_script(Racer)
	return n


func _start_race() -> void:
	stage = "race"
	clock = 0.0
	main.pause_controls(false)
	for r in rivals:
		r.go = true
	main.show_message("GO!", 1.2)


func _show_gate() -> void:
	var last := gate >= gates.size() - 1
	var s := Racer.spot(course, course_dist, gates[gate], 0.0)
	var d: Vector3 = s[1]
	var w := Vector3(d.z, 0, -d.x).normalized() * 6.5
	for k in 2:
		_gate_posts[k].visible = true
		_gate_posts[k].global_position = s[0] + w * (1 if k else -1) + Vector3.UP * 3.0
	_beacon.visible = last
	_beacon.global_position = s[0] + Vector3.UP * 12.0
	target = s[0]


func _race(delta: float) -> void:
	clock += delta
	var p: Vector3 = main.car.global_position
	var t := Racer.track(p, course, course_dist, _here, 500.0)
	if t[2] < 45.0:
		_here = t[0]
	_rescue(t[2], delta)
	if t[2] < 22.0 and t[1] >= gates[gate] - 3.0 and t[1] < gates[gate] + 130.0:
		gate += 1
		if gate >= gates.size():
			_finish_race()
			return
		_show_gate()
		main.hud.ping()
	position_now = 1
	for r in rivals:
		if r.finished < 0.0 and r.along > course_dist[-1] - 14.0:
			r.finished = clock
		if r.finished >= 0.0 or r.along > t[1]:
			position_now += 1
		r.lead = r.along - t[1]
		r.road = main.car.road


var _astray := 0.0
## Long off the course, or past a missed gate: say what to do about it.
func _rescue(off: float, delta: float) -> void:
	_astray = _astray + delta if off > 45.0 else 0.0
	if _astray > 4.0:
		_astray = -6.0
		main.show_message("Off the course: %s puts you back" % Keys.key_name("reset_car"), 3.0)


## Back onto the course just before the next gate that has not been passed.
func back_on_course() -> void:
	var s := Racer.spot(course, course_dist, maxf(gates[gate] - 90.0, 4.0), 1.0)
	main.car.place(MapData.facing(s[0], s[1]))
	main.camera.snap()


func _finish_race() -> void:
	results = rivals.map(func(r: Racer) -> Array: return [r.called, r.along, r.finished])
	var q: Dictionary = job.race
	var best := career.record(q.id, clock)
	var time := clock_text(clock)
	if online_race:
		main.net.race_done(clock)
		_end(true, "FINISHED", ["Your time  " + time])
		return
	var place := position_now
	if q.rivals == 0:
		# Medal times come from the course length: gold averages 205 km/h.
		var fast: float = course_dist[-1] / clock * 3.6
		place = 1 if fast > 205.0 else 2 if fast > 165.0 else 3 if fast > 130.0 else 4
	var pay := roundi(q.prize * [1.0, 0.5, 0.25, 0.0][place - 1])
	var lines := ["Time  " + time + ("   NEW BEST" if best else ""), "Prize  $%d" % pay]
	if place == 1:
		career.data.wins += 1
	if pay:
		_pay(pay, roundi(job.points * [1.0, 0.6, 0.35, 0.0][place - 1]), q.name)
	_end(place < 4, ["GOLD", "SILVER", "BRONZE", "FOURTH"][place - 1] if q.rivals == 0 and place < 4 else "NO MEDAL" if q.rivals == 0 else ["YOU WON!", "SECOND", "THIRD", "LAST"][place - 1], lines)


## A friend's race: everybody gets the same course and countdown.
func join_race(i: int, slot: int) -> void:
	if job:
		quit_job("Race starting")
	online_race = true
	job = {kind = "race", title = RACES[i].name, race = RACES[i], pay = 0, points = 0, km = 0.0}
	_line_up(RACES[i], slot)
	changed.emit()


static func clock_text(s: float) -> String:
	return "%d:%04.1f" % [int(s / 60.0), fposmod(s, 60.0)]


func _look_for_places(delta: float) -> void:
	_find -= delta
	if _find > 0.0 or not career.on or stage in ["line_up", "count", "race"]:
		return
	_find = 0.5
	var p: Vector3 = main.player().global_position
	for q in places:
		if Vector2(p.x - q[1].x, p.z - q[1].z).length() < q[2] and not q[0] in career.data.found:
			career.find(q[0])
			career.earn(150, 20, "Found " + q[0])
			main.show_message("%s   %d of %d places" % [q[0], career.data.found.size(), places.size()], 3.5)
			return
