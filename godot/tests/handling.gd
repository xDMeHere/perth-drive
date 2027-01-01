extends Node3D
## Measures the car on a flat plane: 0-100 km/h, braking, turning circle, hill hold, reverse.

var car: PerthCar


func _ready() -> void:
	_floor(0.0)
	car = load("res://scenes/car.tscn").instantiate()
	car.player_controlled = false
	add_child(car)
	var res := {}
	await _reset()
	res.ride_height = snappedf(car.global_position.y, 0.001)
	res.wheels_down = car.wheels_on_ground()
	car.throttle = 1.0
	var t := 0
	while car.speed() < 27.78 and t < 1800:
		await get_tree().physics_frame
		t += 1
	res.sec_0_100 = snappedf(t / 60.0, 0.1)
	res.forward_is_plus_z = car.global_position.z > 1.0
	res.drift_m = snappedf(car.global_position.x, 0.01)
	var z := car.global_position.z
	car.throttle = -1.0
	while car.speed() > 0.5:
		await get_tree().physics_frame
	res.brake_100_0_m = snappedf(car.global_position.z - z, 0.1)
	await _wait(180)
	res.reverse_kmh = snappedf(car.speed() * 3.6, 0.1)
	# Flat out, then weave hard at top speed.
	await _reset(-7500.0)
	car.throttle = 1.0
	t = 0
	while t < 3600:
		await get_tree().physics_frame
		t += 1
		if car.speed() * 3.6 > 200.0 and not res.has("sec_0_200"):
			res.sec_0_200 = snappedf(t / 60.0, 0.1)
		if car.speed() * 3.6 > 295.0:
			res.sec_0_295 = snappedf(t / 60.0, 0.1)
			break
	res.top_kmh = snappedf(car.speed() * 3.6, 0.1)
	var worst := 0.0
	var lean := 1.0
	for i in 480:
		car.steer = signf(sin(i * 0.055))
		await get_tree().physics_frame
		worst = maxf(worst, rad_to_deg(absf(_slip())))
		lean = minf(lean, car.global_basis.y.y)
	car.steer = 0.0
	await _wait(90)
	res.weave_300 = {max_slide_deg = snappedf(worst, 0.1), lean_deg = snappedf(rad_to_deg(acos(clampf(lean, -1, 1))), 0.1), kmh_after = snappedf(car.speed() * 3.6, 1), slide_after_deg = snappedf(rad_to_deg(absf(_slip())), 0.1)}
	z = car.global_position.z
	car.throttle = -1.0
	while car.speed() > 0.5:
		await get_tree().physics_frame
	res.brake_from_top_m = snappedf(car.global_position.z - z, 1)
	# Handbrake turns: how far round it slides, and how quickly it is straight again.
	for kmh in [50, 90, 160]:
		await _reset()
		car.throttle = 1.0
		while car.speed() * 3.6 < kmh:
			await get_tree().physics_frame
		car.steer = 1.0
		car.handbrake = true
		car.throttle = 0.5
		var most := 0.0
		var from := car.global_basis.z
		for i in 75:
			await get_tree().physics_frame
			most = maxf(most, rad_to_deg(absf(_slip())))
		var turned := rad_to_deg(from.angle_to(car.global_basis.z))
		var kept := car.linear_velocity.length() * 3.6
		car.handbrake = false
		car.steer = 0.0
		car.throttle = 0.6
		var back := 0
		while rad_to_deg(absf(_slip())) > 4.0 and back < 300:
			await get_tree().physics_frame
			back += 1
			if kmh == 90 and back % 15 == 1 and OS.get_cmdline_user_args().has('trace'):
				print('T ', back, ' slip ', snappedf(rad_to_deg(_slip()), 1), ' spin ', snappedf(car.angular_velocity.y, 0.01), ' v ', snappedf(car.speed() * 3.6, 1), ' steer ', snappedf(car.steering, 0.01), ' drift ', snappedf(car.drift, 0.01), ' wheels ', car.wheels_on_ground())
		res["handbrake_%d" % kmh] = {slide_deg = snappedf(most, 1), turned_deg = snappedf(turned, 1), speed_kept = snappedf(kept, 1), straight_after_s = snappedf(back / 60.0, 0.1)}
	await _reset()
	car.handbrake = false
	for kmh in [15, 50, 90, 180]:
		await _reset()
		var lo := Vector3.INF
		var hi := -Vector3.INF
		car.throttle = 1.0
		while car.speed() * 3.6 < kmh:
			await get_tree().physics_frame
		car.steer = 1.0
		var tilt := 1.0
		for i in 1200:
			car.throttle = 0.6 if car.speed() * 3.6 < kmh else 0.0
			await get_tree().physics_frame
			tilt = minf(tilt, car.global_basis.y.y)
			if i > 240:
				lo = lo.min(car.global_position)
				hi = hi.max(car.global_position)
		res["turn_%d" % kmh] = {diameter_m = snappedf(hi.x - lo.x, 0.1), kmh = snappedf(car.speed() * 3.6, 0.1), max_lean_deg = snappedf(rad_to_deg(acos(clampf(tilt, -1, 1))), 0.1), went_right = car.global_position.x < 0 or lo.x < -1}
	await _reset()
	_floor(deg_to_rad(11.3), 2000.0)
	car.place(Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(11.3)), Vector3(2000, 0.5, 0)))
	await _wait(120)
	var p := car.global_position
	await _wait(600)
	res.hill_20pct_creep_m = snappedf(car.global_position.distance_to(p), 0.01)
	print("HANDLING ", JSON.stringify(res))
	get_tree().quit()


func _floor(tilt: float, x := 0.0) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(300 if tilt else 3000, 1, 3000 if tilt else 16000)
	c.shape = s
	b.add_child(c)
	b.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(x + (300 if tilt else 0), 0, 0)) * Transform3D(Basis(), Vector3(-300 if tilt else 0, -0.5, 0))
	add_child(b)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _slip() -> float:
	var v := car.global_basis.inverse() * car.linear_velocity
	return atan2(v.x, maxf(v.z, 0.5)) if v.length() > 2.0 else 0.0


func _reset(z := 0.0) -> void:
	car.throttle = 0.0
	car.steer = 0.0
	car.handbrake = false
	car.place(Transform3D(Basis(), Vector3(0, 0.25, z)))
	await _wait(120)
