extends Node
## Pictures of weather and times of day, and a count of traffic light behaviour.
var main: Node3D
func _ready() -> void:
	var dir := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	var t := Time.get_ticks_msec()
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.world.changing_weather = false
	main.world.pace = 0.0
	main.car.player_controlled = false
	main.police.enabled = false
	print("LIGHTS ", main.signals.junctions.size(), " junctions, start took ", Time.get_ticks_msec() - t, " ms")
	$"/root".set_meta("x", 0)
	if dir:
		for k in [["dawn", 4, 6.4, 0], ["noon", 0, 12.0, 0], ["cloudy", 13, 15.0, 1], ["rain", 5, 14.0, 2], ["dusk", 3, 18.0, 0], ["rain_night", 0, 21.0, 2]]:
			main.go_to(k[1])
			main.world.set_hour(k[2])
			main.world.set_weather(k[3], true)
			await _wait(4.0)
			await _shot(dir, k[0])
	# A signalled junction: stand near it and watch.
	main.world.set_weather(0, true)
	main.world.set_hour(10)
	var j: int = -1
	for q in main.signals.junctions:
		var p: Vector3 = main.signals.junctions[q][0][0]
		if p.distance_to(MapData.spawn_transform(0).origin) < 500.0 and main.signals.junctions[q].size() >= 3:
			j = q
			break
	var e: Array = main.signals.junctions[j][0]
	main.car.place(MapData.facing(e[0] - e[1] * 26.0 - Vector3(e[1].z, 0, -e[1].x) * -e[3] * 1.4 + Vector3.UP, e[1]))
	main.traffic.refill()
	main.camera.snap()
	await _wait(5.0)
	if dir:
		await _shot(dir, "lights")
	var ran := 0
	var crossed := 0
	var was := {}
	for i in 60 * 80:
		await get_tree().physics_frame
		for c in main.traffic.cars:
			if was.has(c) and not c.loose and c.global_position.distance_to(was[c]) < 3.0:
				ran += int(main.signals.ran_red(was[c], c.global_position))
			was[c] = c.global_position
	var still := 0
	for c in main.traffic.cars:
		still += int(c.still > 20.0)
	print("LIFE ", {ran_red = ran, cars = main.traffic.cars.size(), stuck_over_20s = still})
	# Drift for smoke and marks.
	if dir:
		main.traffic.set_enabled(false)
		main.go_to(10)
		main.car.player_controlled = false
		main.car.linear_velocity = main.car.global_basis.z * 26.0
		main.car.throttle = 0.5
		main.car.steer = 0.8
		main.car.handbrake = true
		await _wait(1.3)
		await _shot(dir, "drift")
	get_tree().quit()
func _wait(s: float) -> void:
	for i in int(s * 60):
		await get_tree().physics_frame
func _shot(d: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(d.path_join(n + ".png"))
