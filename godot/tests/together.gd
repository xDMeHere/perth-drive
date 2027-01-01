extends Node
## Two or three copies of the game on this computer play together and check that they see the same things.
## role=host or role=join, to=code or address, out=folder for pictures (optional), secs=how long
var main: Node3D
var opt := {role = "host", out = "", n = "0"}
var res := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	main = preload("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)      # the same place as in the real game, so a server can talk to it
	await main.ready
	main.car.player_controlled = false
	main.world.changing_weather = false
	main.net.my_name = opt.role + opt.n
	main.net.status.connect(func(t: String) -> void: print("STATUS ", opt.role, opt.n, " ", t))
	await get_tree().create_timer(0.5).timeout
	if opt.role == "host":
		main.world.set_hour(16.0)
		main.world.set_weather(1, true)
		main.net.host()
		await _wait(14.0)
	else:
		await _wait(1.0 + float(opt.n))
		main.net.join(opt.get("to", "127.0.0.1"))
		await _wait(11.5 - float(opt.n))
	var net: Net = main.net
	res.friends = net.friends.size()
	res.leads = net.leads
	res.hour = snappedf(main.world.hour, 0.05)
	res.weather = main.world.weather
	res.signal_clock = snappedf(main.signals.clock, 0.1)
	res.at = (main.car.global_position as Vector3).round()
	res.friends_at = net.friend_positions().map(func(p: Vector3) -> Vector3: return p.round())
	res.own_traffic = main.traffic.cars.size()
	res.own_people = main.crowd.people.size()
	res.shared_cars = net._cars.size()
	res.shared_people = net._people.size()
	await _shot("together")
	# Smoothness: how unevenly do shared cars move from frame to frame?
	var jumps := 0
	var steps := 0
	var was := {}
	for i in 240:
		await get_tree().physics_frame
		for k in net._cars:
			var p: Vector3 = net._cars[k].global_position
			if was.has(k):
				steps += 1
				jumps += int(was[k].distance_to(p) > maxf(net._cars[k].velocity().length(), 2.0) / 60.0 * 2.5 + 0.05)
			was[k] = p
	res.jerky_pct = snappedf(100.0 * jumps / maxi(steps, 1), 0.1)
	# The guest gets out, then is chased, then runs somebody over on the host's street.
	if opt.role == "join":
		if opt.n == "0":
			main.leave_car()
			await _wait(2.0)
			res.out = main.on_foot
			main.enter_car(true)
			var hits := [0]
			var said := [0]
			for t in 8:
				for p in net._people.values():
					var f: Vector3 = p.who.global_basis.z
					if p.who.action == "" and p.speed > 0.5:
						main.car.place(Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), p.who.global_position - f * 13.0 + Vector3.UP * 0.3))
						main.car.linear_velocity = f * 22.0
						print("AIM ", p.who.global_position.round(), " ", f.snappedf(0.1))
						break
				await _wait(1.5)
				hits[0] = main.police.stats.crimes
			res.crimes_as_guest = hits[0]
			main.police._report("Test", 2.0)
			await _wait(5.0)
			res.my_police = main.police.units.size()
			main.go_to(13)
			await _wait(4.0)
			res.far_away_leads = net.leads
			res.far_away_traffic = main.traffic.cars.size()
	else:
		var seen_foot := false
		var police := 0
		var down := 0
		var near := Vector3(99, 0, 99)
		for i in 60 * 24:
			await get_tree().physics_frame
			seen_foot = seen_foot or net.walkers().size() > 0
			police = maxi(police, net._cars.values().filter(func(c: RemoteCar) -> bool: return c.chasing).size())
			down = main.crowd.stats.knocked
			for f in net.friends.values():
				if f.car.velocity().length() > 8.0:
					for p in main.crowd.people:
						var l: Vector3 = f.car.global_transform.affine_inverse() * p.who.global_position
						if Vector2(l.x, l.z).length() < Vector2(near.x, near.z).length():
							near = l
							res.closest_pass = [l.snappedf(0.1), p.mood, snappedf(f.car.velocity().length(), 0.1)]
		res.saw_friend_on_foot = seen_foot
		res.saw_friends_police = police
		res.people_knocked_on_host = down
	# A race for everybody: the guest starts it.
	if opt.has("race"):
		if opt.role == "join" and opt.n == "0":
			main.net.start_race(1)
		await _wait(12.0)
		res.race = [main.jobs.stage, main.jobs.job.get("title"), main.jobs.online_race, main.jobs.rivals.size(), main.car.global_position.round(), main.net.friend_positions().map(func(p: Vector3) -> Vector3: return p.round())]
		if opt.role == "join":
			main.net.race_done(83.4)
		await _wait(1.0)
		await _shot("race")
	res.packets = net.stats
	print("TOGETHER ", opt.role, opt.n, " ", JSON.stringify(res))
	if opt.role == "host":
		net.leave("closing")
	else:
		await _wait(8.0)
		print("AFTER HOST LEFT ", opt.n, " online ", net.online, " leads ", net.leads, " friends ", net.friends.size())
	get_tree().quit()

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(n: String) -> void:
	if opt.out:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(opt.out.path_join(n + "_" + opt.role + opt.n + ".png"))
