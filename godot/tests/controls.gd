extends Node
## Presses the real keys and checks that the game responds. Godot --path godot res://tests/controls.tscn -- out=/some/folder

var main: Node3D
var res := {}


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await get_tree().create_timer(0.1).timeout
	_key(code, false)
	await get_tree().create_timer(0.1).timeout


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("out=") + "/" + n + ".png")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		res.lost_focus = true  # Godot lets go of all keys, so the driving results below don't count


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var car: PerthCar = main.car
	await _wait(1.0)
	var p := car.global_position
	_key(KEY_W, true)
	var worst := 0.0
	var n := 0
	var t := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t < 5000000:
		var a := Time.get_ticks_usec()
		await get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - a) / 1000.0)
		n += 1
	res.fps = snappedf(n / 5.0, 0.1)
	res.worst_frame_ms = snappedf(worst, 0.1)
	res.w_kmh = roundi(car.speed() * 3.6)
	res.w_contact = str(car.get_colliding_bodies()) + str(car.global_position.round())
	res.w_metres = roundi(car.global_position.distance_to(p))
	await _shot("c_chase")
	_key(KEY_W, false)
	_key(KEY_SPACE, true)
	await _wait(3.5)
	_key(KEY_SPACE, false)
	res.handbrake_kmh = roundi(car.speed() * 3.6)
	_key(KEY_S, true)
	await _wait(2.0)
	_key(KEY_S, false)
	res.s_kmh = roundi(car.speed() * 3.6)
	main.go_to(3)
	await _wait(0.5)
	var h := car.global_rotation.y
	_key(KEY_W, true)
	_key(KEY_D, true)
	await _wait(1.5)
	_key(KEY_D, false)
	_key(KEY_W, false)
	res.d_turns_right = angle_difference(h, car.global_rotation.y) < -0.05
	await _tap(KEY_R)
	await _wait(0.4)
	res.r_dist_to_road = snappedf(MapData.nearest_road(car.global_position).distance, 0.1)
	await _tap(KEY_TAB)
	res.tab_place = MapData.spawns[main.place].name
	await _tap(KEY_N)
	res.n_night = main.world.night
	await _tap(KEY_C)
	await _wait(0.8)
	await _shot("c_far_night")
	await _tap(KEY_C)
	await _tap(KEY_N)
	await _wait(0.5)
	await _shot("c_bonnet")
	res.traffic = main.traffic.cars.size()
	await _tap(KEY_T)
	res.t_off = main.traffic.cars.size()
	await _tap(KEY_T)
	await _wait(1.0)
	res.t_on = main.traffic.cars.size()
	await _tap(KEY_H)
	res.h_hides_help = not main.get_node("HUD/Help").visible
	car.place(Transform3D(Basis(), Vector3(300, 1, 700)))  # into the river
	await _wait(2.5)
	res.traffic_after_rescue = main.traffic.cars.size()
	res.river_rescue = car.global_position.y > 0.5
	res.after_rescue = [roundi(car.global_position.x), roundi(car.global_position.z)]
	print("CONTROLS ", JSON.stringify(res))
	get_tree().quit()
