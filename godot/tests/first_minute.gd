extends Node
## The real game from its title screen, with real key presses, as a new player sees it.  -- FOLDER
var dir := ""
var main: Node3D


func _ready() -> void:
	dir = OS.get_cmdline_user_args()[0]
	var tree := get_tree()
	tree.current_scene = null      # so that changing scene leaves this node alone
	await tree.process_frame
	tree.change_scene_to_file("res://scenes/main.tscn")
	for i in 5:
		await tree.process_frame
	main = tree.current_scene
	main.career.file = "user://test_first.json"      # never the player's own save
	await _wait(2.0)
	await _shot("1_title")
	_say("title")
	await _tap(KEY_ENTER)
	await _wait(3.0)
	_say("after enter")
	await _shot("2_start")
	_key(KEY_W, true)
	await _wait(4.0)
	await _shot("3_driving")
	_say("driving")
	_key(KEY_W, false)
	await _tap(KEY_Y)
	await _wait(0.5)
	await _shot("4_jobs")
	_say("phone")
	await _tap(KEY_ESCAPE)
	await _wait(0.3)
	_say("phone closed")
	await _tap(KEY_ESCAPE)
	await _wait(0.5)
	await _shot("5_pause")
	_say("paused")
	await _tap(KEY_ESCAPE)
	await _wait(0.5)
	_say("back")
	main.jobs.take(main.jobs.offers()[0])
	await _wait(2.0)
	await _shot("6_job")
	_say("job")
	await _tap(KEY_M)
	await _wait(1.0)
	await _shot("7_map")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_U)
	await _tap(KEY_O)
	await _wait(0.6)
	_say("photo")
	await _shot("8_photo")
	await _tap(KEY_O)
	await _wait(0.5)
	_say("end")
	for f in ["", ".bak", ".new"]:
		DirAccess.remove_absolute(main.career.file + f)
	tree.quit()


func _say(n: String) -> void:
	print("FIRST ", n, " paused ", get_tree().paused, " menu ", main.menu.visible, " phone ", main.phone.visible, " career ", main.career.on, " kmh ", roundi(main.car.speed() * 3.6), " job ", main.jobs.job.get("title"))


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _tap(k: Key) -> void:
	_key(k, true)
	await _wait(0.1)
	_key(k, false)
	await _wait(0.1)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
