extends Node
## Plays through the people and police features in the real game and reports what happened.

var main: Node3D
var out := {}
var shots := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if args else ""
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.crowd.seed_with(5)
	main.traffic.seed_with(5)
	main.car.player_controlled = false
	if not args.has('quick'):
		await _people()
		await _foot()
		await _knock()
	await _arrest()
	await _escape()
	await _ram()
	print("GAMEPLAY ", JSON.stringify(out, "  "))
	get_tree().quit()


var _n := 0
func _physics_process(_d: float) -> void:
	_n += 1
	if _n % 120 == 0 and OS.get_cmdline_user_args().has('trace') and main and main.police.stars > 0:
		var s := "%5.1f stars %d seen %s lost %.1f foot %s v %.0f |" % [_n / 60.0, main.police.stars, main.police.seen, main.police.lost, main.on_foot, main.police.player_velocity().length() * 3.6]
		for u in main.police.units:
			if u.officer:
				var o: Walker = u.officer
				s += " {to player %s goal %s on floor %s wall %s}" % [main.police.player_position() - o.global_position, o.goal, o.is_on_floor(), o.get_last_slide_collision().get_collider() if o.get_last_slide_collision() else null]
				s += ' side %s stuck %.1f vel %s' % [o.side, o.stuck, o.velocity]
			if u.global_basis.y.y < 0.3:
				s += " FLIPPED at %s" % u.global_position
			s += " [gap %.0f v %.0f lim? thr %.1f hold %s stuck %.1f off %s path %d/%d]" % [u.global_position.distance_to(main.police.player_position()), u.speed() * 3.6, u.throttle, u.hold, u.stuck, ("%.1f" % u.officer.global_position.distance_to(main.police.player_position())) if u.officer else "-", u.at, u.path.size()]
		print(s)


func _wait(s: float) -> void:
	for i in int(s * 60):
		await get_tree().physics_frame


func _shot(n: String) -> void:
	if shots:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join(n + ".png"))


func _until(f: Callable, s: float) -> float:
	for i in int(s * 60):
		if f.call():
			return snappedf(i / 60.0, 0.1)
		await get_tree().physics_frame
	return -1.0


func _people() -> void:
	var r := {}
	for i in [0, 12, 5]:
		main.go_to(i)
		await _wait(8.0)
		var c: Crowd = main.crowd
		var inside := 0
		var off := 0
		var was := []
		for p in c.people:
			was.append(p.who.global_position)
			var q := PhysicsPointQueryParameters3D.new()
			q.position = p.who.global_position + Vector3.UP * 1.0
			q.collision_mask = 2
			inside += int(not get_tree().root.world_3d.direct_space_state.intersect_point(q).is_empty())
			var y: Variant = c._floor_at(p.who.global_position)
			off += int(y == null or absf(y - p.who.global_position.y) > 0.12)
		var list := c.people.duplicate()
		await _wait(4.0)
		var far := 0.0
		for k in list.size():
			if c.people.has(list[k]):
				far += was[k].distance_to(list[k].who.global_position) / list.size()
		r[MapData.spawns[i].name] = {people = list.size(), inside_walls = inside, feet_off_ground = off, average_walked_in_4s = snappedf(far, 0.1), ms_per_frame = snappedf(c.stats.usec / 1000.0 / 720.0, 0.01)}
		c.stats.usec = 0
	out.people = r


func _foot() -> void:
	main.go_to(0)
	await _wait(3.0)
	var got_out: bool = main.leave_car()
	await _wait(0.5)
	var a: Vector3 = main.hero.global_position
	main.camera.yaw = atan2(main.car.global_basis.z.x, main.car.global_basis.z.z)
	Input.action_press("accelerate")
	await _wait(1.5)
	var walk: float = main.hero.speed()
	Input.action_press("sprint")
	await _wait(1.5)
	var run: float = main.hero.speed()
	await _shot("foot_run")
	Input.action_release("accelerate")
	Input.action_release("sprint")
	await _wait(1.0)
	var moved: float = a.distance_to(main.hero.global_position)
	# Go and say hello to somebody.
	var said := false
	for p in main.crowd.people:
		if p.mood == "walk" and p.who.global_position.distance_to(main.hero.global_position) < 90.0:
			var w: Vector3 = p.who.global_position
			main.hero.place(w + p.who.global_basis.z * 2.2 + Vector3.UP * 0.1, -p.who.global_basis.z)
			main.camera.yaw = main.hero.global_rotation.y + 0.9
			await _wait(0.3)
			said = main.crowd.greet(main.hero.global_position)
			await _wait(1.2)
			await _shot("foot_talk")
			break
	var refused: bool = not main.enter_car() or main.hero.global_position.distance_to(main.car.global_position) < 4.0
	main.hero.place(main.car.global_position + main.car.global_basis.x * 1.8 + Vector3.UP * 0.2, main.car.global_basis.z)
	await _wait(0.3)
	out.on_foot = {got_out = got_out, walk_speed = snappedf(walk, 0.1), run_speed = snappedf(run, 0.1), moved = snappedf(moved, 0.1), greeting = said, needs_to_be_near_car = refused, got_in = main.enter_car() or not main.on_foot}


func _aim_at_person(kmh: float, alert: bool) -> bool:
	for p in main.crowd.people:
		if p.mood == "walk" and p.who.global_position.distance_to(main.car.global_position) > 15.0:
			var f: Vector3 = p.who.global_basis.z
			p.nervous = 1.0 if alert else 0.0
			var at: Vector3 = p.who.global_position - f * (14.0 if not alert else 26.0) + Vector3.UP * 0.4
			main.car.place(Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), at))
			main.car.linear_velocity = f * kmh / 3.6
			main.car.throttle = 0.4
			return true
	return false


func _knock() -> void:
	main.go_to(0)
	await _wait(4.0)
	var c: Crowd = main.crowd
	var r := {tries = 0, knocked = 0, dodged = 0, fled = 0}
	for i in 10:
		var k: int = c.stats.knocked
		var d: int = c.stats.dodged
		if _aim_at_person([25.0, 40.0, 60.0, 80.0][i % 4], i % 2 == 0):
			r.tries += 1
			await _wait(1.1)
			if i == 3:
				await _shot("knock")
			main.car.throttle = 0.0
			await _wait(1.5)
			r.knocked += mini(c.stats.knocked - k, 1)
			r.dodged += mini(c.stats.dodged - d, 1)
	r.fled = c.stats.fled
	r.stars = main.police.stars
	r.crimes = main.police.stats.crimes
	out.knocking_people = r


func _arrest() -> void:
	main.go_to(0)
	await _wait(3.0)
	main.police._report("Test", 2.0)
	main.car.throttle = 0.0
	var first := await _until(func() -> bool: return not main.police.units.is_empty(), 10.0)
	var near := await _until(func() -> bool: return main.police.seen, 60.0)
	var step := await _until(func() -> bool: return main.police.stats.officers > 0, 40.0)
	await _wait(0.8)
	await _shot("arrest")
	var done := await _until(func() -> bool: return main.police.stats.arrests > 0, 30.0)
	await _shot("busted")
	await _wait(4.5)
	out.arrest_in_car = {first_car_s = first, seen_s = near, officer_out_s = step, arrested_s = done, stars_after = main.police.stars, units_after = main.police.units.size(), can_drive_again = not main.on_foot and main.car.player_controlled}
	# On foot, hands up.
	main.car.player_controlled = false
	await _wait(1.0)
	main.leave_car()
	main.police._report("Test", 1.0)
	Input.action_press("surrender")
	var n: int = main.police.stats.arrests
	var t := await _until(func() -> bool: return main.police.stats.arrests > n, 90.0)
	Input.action_release("surrender")
	await _wait(4.5)
	out.surrender_on_foot_s = t


func _escape() -> void:
	main.go_to(3)
	await _wait(2.0)
	main.car.player_controlled = false
	main.police._report("Test", 1.0)
	await _wait(6.0)
	var t := main.police.seconds_to_escape() as float
	main.world.south.load_now(MapData.spawn_transform(14).origin)
	main.car.place(MapData.spawn_transform(14))
	var s := await _until(func() -> bool: return main.police.stars == 0, 60.0)
	out.escape = {at_least_s = t, took_s = s}


## A real chase: our car follows the road flat out while police hunt it.
func _ram() -> void:
	main.go_to(10)
	await _wait(3.0)
	main.car.player_controlled = false
	main.police._report("Test", 4.0)
	var seen := 0
	var closest := INF
	var flips := 0
	var fastest := 0.0
	var moving := 0
	var total := 0
	for i in 3000:
		var r := MapData.nearest_road(main.car.global_position + main.car.global_basis.z * 14.0, 1, false, true)
		if not r.is_empty():
			var d: Vector3 = r.direction if r.direction.dot(main.car.global_basis.z) > 0 else -r.direction
			var q: Vector3 = main.car.global_transform.affine_inverse() * (r.point + d * 4.0)
			main.car.steer = clampf(-atan2(q.x, maxf(q.z, 1.0)) * 2.0, -1, 1)
		main.car.throttle = 0.6 if main.car.speed() < 17.0 else 0.0
		await get_tree().physics_frame
		seen += int(main.police.seen)
		for u in main.police.units:
			closest = minf(closest, u.global_position.distance_to(main.car.global_position))
			fastest = maxf(fastest, u.speed() * 3.6)
			flips += int(u.global_basis.y.y < 0.3)
			moving += int(u.speed() > 3.0)
			total += 1
		if i == 1500:
			await _shot("chase")
	out.chase = {seconds = 50, seen_share = snappedf(seen / 3000.0, 0.01), closest_m = snappedf(closest, 0.1), police_cars = main.police.units.size(), sent = main.police.stats.spawned, flipped_frames = flips, police_top_kmh = snappedf(fastest, 1), share_moving = snappedf(moving / maxf(total, 1), 0.01), arrests = main.police.stats.arrests}
