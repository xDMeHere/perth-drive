extends Node
## Drives with the imported models in place and takes a picture.  -- folder
func _ready() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.get_node("HUD").visible = false
	main.traffic_wanted = false
	main.apply_traffic()
	main.go_to(6)
	var car: PerthCar = main.car
	var t := car.global_transform
	car.place(Transform3D(t.basis, t.origin - t.basis.z * 45.0))
	car.player_controlled = false
	await get_tree().create_timer(1.5).timeout
	var from := car.global_position
	car.throttle = 0.5
	await get_tree().create_timer(1.6).timeout
	print("IMPORTED drove ", snappedf(from.distance_to(car.global_position), 0.1), " m, upright ", snappedf(car.global_basis.y.y, 0.01))
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("imported.png"))
	car.throttle = 1.0
	await get_tree().create_timer(6.0).timeout
	print("IMPORTED after the tower: speed ", snappedf(car.speed() * 3.6, 1), " km/h, distance to it ", snappedf(car.global_position.distance_to(main.get_node("Mods").placed.values()[0].global_position), 0.1))
	get_tree().quit()
