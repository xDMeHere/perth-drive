extends Node
## Pictures of the title screen and every menu page:  -- FOLDER

func _ready() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.show_title()
	main.menu.open()
	for i in 150:
		await get_tree().process_frame
	for p in ["main", "friends", "settings", "controls"]:
		main.menu.show_page(p)
		for i in 5:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("menu_%s.png" % p))
	# Every quality level must work.
	for q in 3:
		main.menu.set_quality(q)
		for i in 60:
			await get_tree().process_frame
		print("MENU quality ", q, " fps ", Engine.get_frames_per_second())
	get_tree().quit()
