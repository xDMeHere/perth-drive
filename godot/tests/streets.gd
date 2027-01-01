extends Node
## Pictures of real street corners from eye height, with the traffic, people and signs.  -- folder "Hay Street/William Street" ...


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.get_node("HUD").visible = false
	main.world.changing_weather = false
	main.police.enabled = false
	for i in range(1, args.size()):
		var at := Vector3.INF
		var along := Vector3.BACK
		var pair := args[i].split("/")
		var seen := {}
		for w in MapData.ways:
			if w.name in pair:
				for n in w.nodes:
					if seen.has(int(n)) and seen[int(n)] != w.name and at == Vector3.INF:
						at = MapData.nodes[int(n)]
					seen[int(n)] = w.name
		if at == Vector3.INF:
			print("STREETS no corner ", args[i])
			continue
		main.start_at(at)
		await get_tree().create_timer(4.0).timeout
		var r := MapData.nearest_road(at, 1)
		along = r.direction
		var cam := Camera3D.new()
		add_child(cam)
		cam.fov = 62
		cam.far = 9000
		cam.global_position = at - along * 15.0 + along.cross(Vector3.UP) * 1.0 + Vector3.UP * 2.2
		cam.look_at(at + along * 30.0 + Vector3.UP * 4.0)
		cam.make_current()
		for k in 5:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].path_join("c%d.png" % i))
		print("STREETS ", args[i], " ", at.round(), " fps ", Engine.get_frames_per_second())
		cam.queue_free()
	get_tree().quit()
