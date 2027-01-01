class_name PhotoMode
extends Camera3D
## Free camera for pictures. O opens it; the game stands still meanwhile, unless friends are playing.

var main: Node3D
var on := false
var _yaw := 0.0
var _pitch := 0.0
var _hint := Label.new()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	far = 40000.0
	near = 0.1
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_hint = Look.label("WASD and mouse: move    Q and E: down and up    Scroll: zoom    Enter: save the picture    O or Esc: back", 17)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_hint.process_mode = PROCESS_MODE_ALWAYS


func open() -> void:
	on = true
	var layer := CanvasLayer.new()
	layer.name = "PhotoHint"
	add_child(layer)
	layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	global_transform = main.camera.global_transform
	fov = main.camera.fov
	_yaw = rotation.y
	_pitch = rotation.x
	current = true
	main.get_node("HUD").visible = false
	main.pause_controls(true)
	main.hold(true)


func close() -> void:
	on = false
	var l := get_node("PhotoHint")
	l.remove_child(_hint)
	l.free()
	main.camera.current = true
	main.get_node("HUD").visible = true
	main.hold(false)
	main.pause_controls(false)


func _unhandled_input(e: InputEvent) -> void:
	if not on:
		return
	get_viewport().set_input_as_handled()
	if e is InputEventMouseMotion:
		_yaw -= e.relative.x * 0.0025
		_pitch = clampf(_pitch - e.relative.y * 0.0025, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		fov = clampf(fov * (0.93 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.07), 12.0, 100.0)
	elif e.is_action_pressed("ui_cancel") or e.is_action_pressed("photo_mode"):
		close()
	elif e.is_action_pressed("ui_accept") and e is InputEventKey:
		_shoot()


func _shoot() -> void:
	_hint.visible = false
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://photos")
	var f := "user://photos/Perth %s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")
	get_viewport().get_texture().get_image().save_png(f)
	_hint.text = "Saved: " + ProjectSettings.globalize_path(f)
	_hint.visible = true


func _process(delta: float) -> void:
	if not on:
		return
	rotation = Vector3(_pitch, _yaw, 0)
	var m := Vector3(Input.get_axis("steer_left", "steer_right"), float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)), -Input.get_axis("reverse", "accelerate"))
	position += global_basis * m * delta * (30.0 if Input.is_action_pressed("sprint") else 8.0)
	# Not too far away, and never under the ground.
	var home: Vector3 = main.player().global_position
	position = home + (position - home).limit_length(150.0)
	position.y = maxf(position.y, home.y - 1.0 if home.y > 1.0 else 0.3)
