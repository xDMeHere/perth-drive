extends Node
## Opens the map, searches, starts somewhere, then lets the car follow the sat nav to Willetton. -- /folder for pictures
var main: Node3D
var out := ""
var log_turns := []


func _shot(called: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if out:
		await RenderingServer.frame_post_draw
	if out:
		get_viewport().get_texture().get_image().save_png(out.path_join(called + ".png"))


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(1.5)
	var m: BigMap = main.big_map
	m.open(true)
	await _shot("map_start")
	m._search.text = "burren"
	m._look_up("burren")
	await _shot("map_search")
	var names := m._list.get_children().map(func(b: Button) -> String: return b.text)
	m._search.text = "hay str"
	m._look_up("hay str")
	m._list.get_child(0).pressed.emit()
	await _shot("map_zoomed")
	m._on_start()
	await _wait(0.5)
	var at_hay := MapData.nearest_road(main.car.global_position, 2, true)
	# every pair of starting places must have a route
	var fails := []
	var t0 := Time.get_ticks_msec()
	main.nav.go(MapData.spawn_transform(13).origin, "Willetton")
	while main.nav.busy:
		await get_tree().process_frame
	var first := Time.get_ticks_msec() - t0
	var worst := 0
	for a in MapData.spawns.size():
		for b in [0, 6, 11, 14]:
			if a != b:
				var t := Time.get_ticks_msec()
				var ra := MapData.nearest_road(MapData.spawn_transform(a).origin, 3)
				var rb := MapData.nearest_road(MapData.spawn_transform(b).origin, 3)
				if main.nav._graph.get_id_path(ra.b, rb.a).is_empty():
					fails.append([a, b])
				worst = maxi(worst, Time.get_ticks_msec() - t)
	print("NAV search ", names, " started on ", at_hay.get("name"), " first route ms ", first, " worst ms ", worst, " no route ", fails)
	print("NAV km %.1f min %.0f turns %d" % [main.nav._from_start[-1] / 1000.0, main.nav.seconds_left / 60.0, main.nav.turns.size()])
	for t in main.nav.turns:
		print("   %6.0f m  %-12s %s" % [t.at, t.kind, t.text])
	m.open()
	m.zoom = 0.065
	m.at = Vector2(1500, 5500)
	await _shot("map_route")
	m.close()
	await _wait(1.0)
	await _shot("nav_drive")
	# follow it
	main.traffic_wanted = false
	main.apply_traffic()
	main.police.enabled = false
	var car: PerthCar = main.car
	car.player_controlled = false
	var got := [false]
	main.nav.arrived.connect(func() -> void: got[0] = true)
	Engine.time_scale = 1.0
	var t1 := Time.get_ticks_msec()
	var shots := 0
	var slow := 0
	var rescues := 0
	while not got[0] and Time.get_ticks_msec() - t1 < 1100000 and main.nav.active:
		await get_tree().physics_frame
		var nav: SatNav = main.nav
		if nav.route.is_empty():
			break
		var v := car.speed()
		var i := nav._on
		var s := car.global_position.distance_to(nav.route[mini(i + 1, nav.route.size() - 1)])
		var k := mini(i + 1, nav.route.size() - 1)
		var want := 22.0
		var aim := nav.route[k]
		var look := 3.5 + v * 0.35
		var found := s >= look
		while k < nav.route.size() - 2 and s < 90.0:
			var d0 := nav.route[k] - nav.route[k - 1]
			var d1 := nav.route[mini(k + 2, nav.route.size() - 1)] - nav.route[k]
			var bend := absf(Vector2(d0.x, d0.z).angle_to(Vector2(d1.x, d1.z)))
			if d0.length() > 0.3:
				want = minf(want, sqrt(pow(clampf(7.0 / maxf(bend, 0.01), 3.5, 22.0), 2) + 2.0 * 4.0 * s))
			s += nav.route[k].distance_to(nav.route[k + 1])
			k += 1
			if not found and s >= look:
				aim = nav.route[k]
				found = true
		var q := car.global_transform.affine_inverse() * aim
		var lim := minf(deg_to_rad(car.max_steer_deg), atan(2.66 * car.cornering / maxf(v * v, 0.1)))
		car.steer = clampf(-atan2(2.66 * 2.0 * q.x, maxf(q.x * q.x + q.z * q.z, 1.0)) / lim, -1, 1)
		car.throttle = clampf((want - v) * 0.5, -1, 1)
		slow = slow + 1 if v < 1.0 else 0
		if Engine.get_physics_frames() % 600 == 0:
			print("NAVAT ", (Time.get_ticks_msec() - t1) / 1000, " s ", car.global_position.round(), " ", int(v * 3.6), " km/h  next ", nav.next_turn.get("text"), " in ", nav.next_turn.get("metres"), " k ", i, " aim ", q.round(), " want ", snappedf(want, 0.1))
		if slow > 300:
			slow = 0
			rescues += 1
			main.reset_to_road()
		if nav.next_turn and (log_turns.is_empty() or log_turns[-1] != nav.next_turn.text):
			log_turns.append(nav.next_turn.text)
			if out and shots < 4 and nav.next_turn.metres < 300.0:
				shots += 1
				_shot("nav_%d" % shots)
	print("NAV arrived ", got[0], " rescues ", rescues, " reroutes ", main.nav.reroutes, " at ", MapData.suburb(car.global_position), " ", car.global_position.round(), " seconds ", (Time.get_ticks_msec() - t1) / 1000)
	get_tree().quit()
