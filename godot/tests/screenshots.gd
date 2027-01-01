extends Node
## Saves pictures of the running game. Godot --path godot res://tests/screenshots.tscn -- out=/some/folder

func _ready() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=") + "/"
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.car.player_controlled = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for night in [false, true]:
		main.world.set_night(night)
		main.car.set_lights(night)
		for i in MapData.spawns.size():
			main.go_to(i)
			main.car.throttle = 0.35
			await get_tree().create_timer(1.2).timeout
			var n := 0
			var t := Time.get_ticks_usec()
			while n < 60:
				await get_tree().process_frame
				n += 1
			var ms := (Time.get_ticks_usec() - t) / 60000.0
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out + "%s_%d.png" % ["night" if night else "day", i])
			print("SHOT ", night, " ", MapData.spawns[i].name, " %.1f ms, %d draws, %.2fM triangles, %.0f MB video" % [ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1e6])
	get_tree().quit()
