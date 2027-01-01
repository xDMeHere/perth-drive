extends Node
## Plays the career by itself: jobs, a race, a getaway, damage, the garage, and saving.  -- [pictures=FOLDER] [jobs=N] [race=ID]
## Needs a window for the pictures.

var main: Node3D
var bot := Bot.new()
var shots := ""
var out := {}


func _ready() -> void:
	var opt := {jobs = "4", race = "river", most = "700", pictures = "", seed = "5"}
	if "log" in OS.get_cmdline_user_args():
		opt.log = "1"
	if "courses" in OS.get_cmdline_user_args():
		opt.courses = "1"
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	shots = opt.pictures
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.damage.process_mode = Node.PROCESS_MODE_INHERIT
	main.career.file = "user://test_career.json"
	main.jobs._rng.seed = int(opt.seed)
	if opt.has("courses"):
		await _courses()
		return
	bot.main = main
	add_child(bot)
	main.police.message.connect(func(t: String) -> void: print("CAREER police: ", t, "  at ", main.car.global_position.round(), " ", roundi(main.car.speed() * 3.6), " km/h"))
	main.damage.hurt.connect(func(n: float) -> void:
		var st := PhysicsServer3D.body_get_direct_state(main.car.get_rid())
		var who := []
		for i in st.get_contact_count():
			who.append(str(st.get_contact_collider_object(i).name if st.get_contact_collider_object(i) else "?") + str(st.get_contact_local_normal(i).snappedf(0.1)))
		if opt.has("log"):
			print("CAREER hurt ", snappedf(n, 0.1), " -> ", roundi(main.damage.health), " at ", main.car.global_position.round(), " ", roundi(main.car.speed() * 3.6), " km/h ", who))
	main.start_career(true)
	await _wait(1.0)
	await _shot("hud")
	main.phone.open(0)
	await _wait(0.3)
	await _shot("phone_jobs")
	main.phone.show_tab(1)
	await _wait(0.2)
	await _shot("phone_garage")
	main.phone.show_tab(2)
	await _wait(0.2)
	await _shot("phone_progress")
	main.phone.close()
	out.jobs = []
	main.jobs.finished.connect(func(won: bool, title: String, lines: Array) -> void:
		out.last = [won, title, lines]
		out.rivals = main.jobs.results)
	for i in int(opt.jobs):
		var list: Array = main.jobs.offers()
		var j: Dictionary = list[i % 5]
		var before: int = main.career.data.money
		main.police.enabled = false      # the bot does not stop for red lights
		main.jobs.take(j)
		var t0 := _now()
		await _until(func() -> bool: return main.jobs.job.is_empty(), 420.0, "carry%d" % i)
		out.jobs.append([j.kind, snappedf(j.km, 0.1), out.get("last"), main.career.data.money - before, roundi(_now() - t0), "hp %d" % main.damage.health])
		if main.jobs.job:
			print("CAREER STUCK ", main.jobs.stage, " at ", main.car.global_position.round(), " to ", main.jobs.target.round(), " nav ", main.nav.active, main.nav.busy, " ", main.nav.route.size(), " goal ", main.nav.goal.round(), " v ", main.car.speed(), " hold ", main.jobs._hold)
			main.jobs.quit_job()
		main.police.clear()
		print("CAREER job ", JSON.stringify(out.jobs[-1]))
	main.police.enabled = true
	print("CAREER resets ", bot.resets)
	# Races
	for id in opt.race.split(","):
		for j in main.jobs.offers():
			if j.kind == "race" and j.race.id == id:
				main.career.data.points = maxi(main.career.data.points, Career.RANKS[j.rank][1])
				main.damage.repair()
				var t0 := _now()
				main.jobs.take(j)
				await _until(func() -> bool: return main.jobs.stage == "count", 20.0, "")
				await _wait(1.0)
				await _shot("race_count")
				await _until(func() -> bool: return main.jobs.job.is_empty(), float(opt.get("most", "700")), "race")
				print("CAREER race ", id, " ", snappedf(main.jobs.course_dist[-1] / 1000.0, 0.1), " km ", JSON.stringify(out.get("last")), " ", out.get("rivals"), " ", roundi(_now() - t0), " s  gate ", main.jobs.gate, "/", main.jobs.gates.size())
				if main.jobs.job:
					await _shot("stuck")
					for r in main.jobs.rivals + [main.car]:
						var st := PhysicsServer3D.body_get_direct_state(r.get_rid())
						var who := []
						for i in st.get_contact_count():
							who.append(str(st.get_contact_collider_object(i).name) + str(st.get_contact_local_normal(i).snappedf(0.1)) + str(st.get_contact_local_position(i).snappedf(0.1)))
						print("CAREER car ", r.global_position.snappedf(0.1), " v ", snappedf(r.speed(), 0.1), " gas ", r.throttle, " steer ", snappedf(r.steer, 0.1), " wheels ", r.wheels_on_ground(), " ", r.get("along"), " ", who)
					print("CAREER STUCK at ", main.car.global_position.round(), " gate at ", main.jobs.target.round(), " track ", Racer.track(main.car.global_position, main.jobs.course, main.jobs.course_dist, main.jobs._here, 500.0), " of ", main.jobs.course_dist[-1], " gates ", main.jobs.gates.slice(main.jobs.gate, main.jobs.gate + 2))
					main.jobs.quit_job()
				break
	await _shot("result")
	# Getaway: caught up with, then hidden.
	for j in main.jobs.offers():
		if j.kind == "run":
			main.jobs.take(j)
	await _wait(3.0)
	out.chase = [main.police.stars, main.jobs.stage]
	main.police.lost = 1000.0
	main.police.seen = false
	await _until(func() -> bool: return main.jobs.job.is_empty(), 60.0, "")
	print("CAREER getaway ", JSON.stringify([out.chase, out.get("last")]))
	# Damage and the garage
	main.car.linear_velocity = Vector3(0, 0, 30)
	await _wait(0.6)
	main.damage.immune = 0.0
	main.car.linear_velocity = Vector3.ZERO
	await _wait(0.2)
	main.damage.immune = 0.0
	main.car.dent(Vector3(0, 0, 1), 0.2)
	out.hurt = main.damage.health
	main.damage.set_health(20.0)
	await _wait(1.5)
	await _shot("damage")
	var eye := Camera3D.new()
	add_child(eye)
	for k in 5:
		main.car.dent(Vector3([0.0, 0.3, -0.4, 1.0, -1.0][k], 0, [1.0, 1.0, 1.0, 0.1, 0.1][k]), 0.2)
	eye.look_at_from_position(main.car.to_global(Vector3(2.6, 1.7, 4.6)), main.car.to_global(Vector3(0, 0.5, 0.6)))
	eye.make_current()
	await _shot("dents")
	main.camera.make_current()
	eye.queue_free()
	main.damage.repair()
	main.career.data.money = 200000
	main.career.data.points = 9000
	for id in GarageCars.ORDER:
		main.career.data.cars[id] = {paint = GarageCars.ORDER.find(id), health = 100.0}
		main.use_car(id)
		await _wait(0.5)
		await _shot("car_" + id)
	main.career.mine().engine = 2
	main.career.save()
	var c := Career.new()
	c.file = main.career.file
	c.start(false)
	out.saved = [c.data.money, c.data.cars.size(), c.data.car, int(c.mine().get("engine", 0)), c.data.jobs]
	print("CAREER ", JSON.stringify({hurt = out.hurt, saved = out.saved, found = main.career.data.found}))
	# A broken save must not stop the game.
	FileAccess.open(c.file, FileAccess.WRITE).store_string("{\"version\":1,\"money\":\"lots\",\"cars\":{\"tank\":3},\"car\":7")
	FileAccess.open(c.file + ".bak", FileAccess.WRITE).store_string("{\"version\":1,\"money\":\"lots\",\"cars\":{\"tank\":3},\"car\":\"tank\",\"points\":1e99}")
	c.start(false)
	print("CAREER broken save -> ", c.data.money, " ", c.data.car, " ", c.data.points)
	c.free()
	for f in ["", ".bak", ".new"]:
		DirAccess.remove_absolute(main.career.file + f)
	get_tree().quit()


func _now() -> float:
	return Engine.get_physics_frames() / 60.0


func _wait(s: float) -> void:
	var t := _now() + s
	while _now() < t:
		await get_tree().physics_frame


func _until(f: Callable, most: float, shot: String) -> void:
	var t := _now()
	var taken := false
	while not f.call() and _now() - t < most:
		await get_tree().physics_frame
		if shot and not taken and _now() - t > 14.0:
			taken = true
			await _shot(shot)


func _shot(n: String) -> void:
	if shots == "":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(n + ".png"))


## Drives the player's car along the sat nav or the race course.
class Bot extends Node:
	var main: Node3D
	var at := 0
	var was := PackedVector3Array()
	var dist := PackedFloat32Array()
	var slow := 0.0
	var back := 0.0
	var idle := 0.0
	var resets := 0

	func _physics_process(delta: float) -> void:
		var car: PerthCar = main.car
		car.player_controlled = false
		car.throttle = 0.0
		car.steer = 0.0
		car.handbrake = false
		var jobs: Jobs = main.jobs
		if jobs.stage in ["line_up", "count", ""] or main.on_foot:
			car.handbrake = true
			return
		var race := jobs.stage == "race"
		var route: PackedVector3Array = jobs.course if race else main.nav.route
		if route.size() < 2:
			if jobs.target.is_finite() and car.global_position.distance_to(jobs.target) > 7.0 and not main.nav.busy:
				main.nav.go(jobs.target, "")
			elif jobs.target.is_finite():
				car.throttle = clampf(-car.speed() * 0.4, -1, 1)
			return
		if route != was:
			was = route
			dist = Racer.measure(route)
			at = 0
		var t := Racer.track(car.global_position, route, dist, at, 300.0)
		if t[2] > 25.0:
			t = Racer.track(car.global_position, route, dist, 0, INF)
		at = t[0]
		var v := maxf(car.speed(), 0.0)
		var aim: Vector3 = Racer.spot(route, dist, t[1] + 5.0 + v * 0.5, 0.5 if race else 1.6)[0]
		var limit := car.top_speed_kmh / 3.6 if race else 16.0
		var i := at + 1
		while i < route.size() - 1 and dist[i] - t[1] < 30.0 + v * v / 10.0:
			var a: Vector3 = route[i] - Racer.spot(route, dist, maxf(dist[i] - 9.0, 0.0), 0.0)[0]
			var b: Vector3 = Racer.spot(route, dist, dist[i] + 9.0, 0.0)[0] - route[i]
			var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
			if bend > 0.07:
				limit = minf(limit, sqrt(car.cornering * (0.55 if race else 0.35) * maxf(7.0, 11.0 / bend) + 10.0 * maxf(dist[i] - t[1] - 5.0, 0.0)))
			i += 1
		if not race:
			limit = minf(limit, sqrt(7.0 * maxf(car.global_position.distance_to(jobs.target) - 4.0, 0.0)))
			# Keep behind cars in front.
			for o in main.traffic.cars:
				var q: Vector3 = car.global_transform.affine_inverse() * o.global_position
				if q.z > 0.0 and q.z < 9.0 + v * 1.4 and absf(q.x) < 1.7:
					limit = minf(limit, maxf(o.velocity().length() + (q.z - 9.0) * 0.5, 0.0))
		var l := car.global_transform.affine_inverse() * aim
		car.steer = clampf(-atan2(l.x, maxf(l.z, 0.5)) * 2.4, -1, 1)
		car.throttle = clampf((limit - v) * 0.5, -1, 1)
		slow = slow + delta if absf(car.speed()) < 0.6 and limit > 3.0 else 0.0
		idle = idle + delta if v < 0.6 and car.global_position.distance_to(jobs.target) > 9.0 else 0.0
		if idle > 15.0:   # behind something that is not moving
			idle = 0.0
			resets += 1
			jobs.back_on_course() if race else main.reset_to_road()
		if back > 0.0:
			back -= delta
			car.throttle = -1.0
			car.steer = -car.steer
		elif slow > 2.5:
			var st := PhysicsServer3D.body_get_direct_state(car.get_rid())
			var who := []
			for k in st.get_contact_count():
				who.append(str(st.get_contact_collider_object(k).name) + str(st.get_contact_local_normal(k).snappedf(0.1)) + str(st.get_contact_local_position(k).snappedf(0.1)))
			print("CAREER bot stuck ", car.global_position.round(), " limit ", roundi(limit), " off ", roundi(t[2]), " at ", roundi(t[1]), " ", who.slice(0, 2))
			back = 1.4
			slow = 0.0
			resets += 1
			if resets % 3 == 0:
				jobs.back_on_course() if race else main.reset_to_road()


## Prints every race course: length, turns, and anything odd such as a U-turn.
func _courses() -> void:
	main.career.start(true)
	var all := Jobs.RACES.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("try="):
			var n := a.trim_prefix("try=").split_floats(",")
			all.append({id = a, name = a, from = Vector3(n[0], 5, n[1]), to = Vector3(n[2], 5, n[3]), rank = 0, prize = 0, rivals = 3})
			if "only" in OS.get_cmdline_user_args():
				all = all.slice(-1) if all.size() == Jobs.RACES.size() + 1 else all
	for q in all:
		main.jobs.job = {kind = "race", race = q, title = q.name, pay = 0, points = 0}
		main.jobs._line_up(q)
		await _until(func() -> bool: return main.jobs.stage == "count", 20.0, "")
		print("CAREER course ", q.id, " ", snappedf(main.jobs.course_dist[-1] / 1000.0, 0.01), " km, straight ", snappedf(q.from.distance_to(q.to) / 1000.0, 0.01), ", sat nav ", roundi(main.nav.seconds_left), " s, ", main.nav.turns.map(func(t: Dictionary) -> String: return t.kind + ":" + t.text.get_slice("into ", 1).left(22)))
		main.jobs.quit_job()
		await _wait(0.3)
	get_tree().quit()
