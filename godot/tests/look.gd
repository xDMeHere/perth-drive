extends Node3D
## Takes pictures: -- out_folder name:x,z,height:look_x,look_z,look_height[:night] ...   Heights are above the ground.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var world: Node3D = preload("res://scenes/world.tscn").instantiate()
	add_child(world)
	var cam := Camera3D.new()
	cam.far = 40000.0
	cam.near = 0.15
	cam.fov = 62.0
	add_child(cam)
	cam.current = true
	world.south.focus = cam
	for i in range(1, args.size()):
		var a := args[i].split(":")
		var p := a[1].split_floats(",")
		var q := a[2].split_floats(",")
		world.south.load_now(Vector3(p[0], 0, p[1]), 800.0)
		world.set_night(a.size() > 3)
		for k in 3:
			await get_tree().physics_frame
		cam.look_at_from_position(Vector3(p[0], _ground(p) + p[2], p[1]), Vector3(q[0], _ground(q) + q[2], q[1]))
		for k in 70:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].path_join(a[0] + ".png"))
		print(a[0], " fps ", Engine.get_frames_per_second(), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " cam ", cam.position)
	get_tree().quit()


func _ground(p: PackedFloat64Array) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p[0], 300, p[1]), Vector3(p[0], -20, p[1]), 1))
	return hit.position.y if hit else 0.0
