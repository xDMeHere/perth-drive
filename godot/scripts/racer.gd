class_name Racer
extends PerthCar
## A rival in a street race. It follows the course, brakes for bends, steers round the other cars, and eases off or pushes on to keep the race close.

var path := PackedVector3Array()
var dist := PackedFloat32Array()     # metres from the start at each point
var at := 0
var along := 0.0
var skill := 1.0                     # how close to the limit it corners
var side := 0.0                      # metres left of the middle
var go := false
var finished := -1.0
var called := ""
var others: Callable = func() -> Array: return []
var lead := 0.0                      # metres ahead of the player
var player: Node3D
var ghost := false
var _ghost_speed := 0.0
var _slow := 0.0
var _tries := 0
var _calm := 0.0
var _back := 0.0
var _swerve := 0.0


static func measure(p: PackedVector3Array) -> PackedFloat32Array:
	var d := PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		d.append(d[-1] + p[i].distance_to(p[i - 1]))
	return d


## How far along the course a place is, looking near point `from`. Returns [point, metres, metres off the line].
static func track(p: Vector3, path: PackedVector3Array, dist: PackedFloat32Array, from: int, ahead := 120.0) -> Array:
	from = clampi(from, 0, path.size() - 2)
	var best := [from, dist[from], INF]
	var first := from
	while first > 0 and dist[from] - dist[first] < 60.0:
		first -= 1
	for i in range(first, path.size() - 1):
		if dist[i] > dist[from] + ahead:
			break
		var c := Geometry3D.get_closest_point_to_segment(p, path[i], path[i + 1])
		var d := c.distance_to(p)
		if d < best[2]:
			best = [i, dist[i] + c.distance_to(path[i]), d]
	return best


## The place `m` metres along, `left` metres to the left, and the direction there.
static func spot(path: PackedVector3Array, dist: PackedFloat32Array, m: float, left: float) -> Array:
	var i := clampi(dist.bsearch(m) - 1, 0, path.size() - 2)
	while i < path.size() - 2 and path[i].distance_to(path[i + 1]) < 0.05:
		i += 1
	var d := (path[i + 1] - path[i]).normalized()
	var p := path[i].lerp(path[i + 1], clampf((m - dist[i]) / maxf(dist[i + 1] - dist[i], 0.01), 0.0, 1.0))
	return [p + Vector3(d.z, 0, -d.x).normalized() * left, d]


func _ready() -> void:
	player_controlled = false
	super()


func _physics_process(delta: float) -> void:
	# Streets far from the player are not loaded, so there the car just follows the course.
	var away := go and player != null and global_position.distance_to(player.global_position) > (260.0 if ghost else 300.0)
	if away != ghost:
		ghost = away
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = ghost
		if ghost:
			_ghost_speed = maxf(speed(), 5.0)
		else:
			var s := spot(path, dist, along, side)
			place(MapData.facing(s[0], s[1]))
			linear_velocity = s[1] * _ghost_speed
	if ghost:
		_glide(delta)
		return
	_steer(delta)
	super(delta)


func _glide(delta: float) -> void:
	while at < path.size() - 2 and dist[at + 1] < along:
		at += 1
	var want := _pace(_ghost_speed) if finished < 0.0 else 0.0
	_ghost_speed = move_toward(_ghost_speed, want, delta * (4.0 if want > _ghost_speed else 9.0))
	along = minf(along + _ghost_speed * delta, dist[-1])
	var s := spot(path, dist, along, side)
	global_transform = MapData.facing(s[0], s[1]).translated(Vector3.DOWN * 0.2)


## The fastest sensible speed here, allowing for the bends ahead.
func _pace(v: float) -> float:
	var grip_left := (cornering * 0.62) * skill * road
	var limit := top_speed_kmh / 3.6
	var i := at + 1
	while i < path.size() - 1 and dist[i] - along < 30.0 + v * v / 11.0:
		var a: Vector3 = path[i] - spot(path, dist, maxf(dist[i] - 9.0, 0.0), 0.0)[0]
		var b: Vector3 = spot(path, dist, dist[i] + 9.0, 0.0)[0] - path[i]
		var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
		if bend > 0.07:
			limit = minf(limit, sqrt(grip_left * maxf(7.0, 11.0 / bend) + 2.0 * 7.0 * maxf(dist[i] - along - 5.0, 0.0)))
		i += 1
	# Keep it close: ease off when far ahead, try harder when far behind.
	return limit * clampf(1.0 - lead / 900.0, 0.82, 1.08)


func _steer(delta: float) -> void:
	handbrake = not go
	throttle = 0.0
	steer = 0.0
	if not go or path.size() < 2:
		return
	var t := track(global_position, path, dist, at)
	at = t[0]
	along = t[1]
	if finished >= 0.0:
		collision_layer = 0          # home already: never in the way at the finish
		collision_mask = 3
		throttle = clampf(-speed() * 0.2, -1.0, 0.0) if speed() > 1.0 else 0.0
		handbrake = speed() < 1.0
	var v := maxf(speed(), 0.0)
	# Move over for cars in front.
	var want_side := side
	for o: Node3D in others.call():
		if o == self or not is_instance_valid(o):
			continue
		var l := global_transform.affine_inverse() * o.global_position
		if l.z > 1.0 and l.z < 9.0 + v * 0.7 and absf(l.x) < 2.4:
			want_side = side + (-2.8 if l.x > 0.0 else 2.8)
	_swerve = lerpf(_swerve, want_side, 1.0 - exp(-2.5 * delta))
	var aim: Vector3 = spot(path, dist, along + 6.0 + v * 0.5, _swerve)[0]
	var limit := _pace(v)
	var l := global_transform.affine_inverse() * aim
	steer = clampf(-atan2(l.x, maxf(l.z, 0.5)) * 2.6, -1.0, 1.0)
	if finished < 0.0:
		throttle = clampf((limit - v) * 0.5, -1.0, 1.0)
	# Stuck on something: back out, and if that fails return to the road.
	_slow = _slow + delta if absf(speed()) < 1.2 and finished < 0.0 else maxf(_slow - delta * 2.0, 0.0)
	if _back > 0.0:
		_back -= delta
		throttle = -1.0
		steer = -steer
	elif _slow > 1.6:
		_back = 1.3
		_slow = 0.0
		_tries += 1
		_calm = 0.0
	_calm += delta
	if _calm > 8.0:
		_tries = 0
	if _tries > 2 or t[2] > 40.0 or global_position.y < -1.2:
		_slow = 0.0
		_back = 0.0
		_tries = 0
		var s := spot(path, dist, along, side)
		place(MapData.facing(s[0], s[1]))
