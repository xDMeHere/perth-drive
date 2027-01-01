extends Node
## Presses P at a corner, as a player would, to choose where the next Blender model goes.
func _ready() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.go_to(6)
	await get_tree().create_timer(1.0).timeout
	var e := InputEventKey.new()
	e.physical_keycode = KEY_P
	e.keycode = KEY_P
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().create_timer(0.5).timeout
	print("MARK ", main.car.global_position, " ", FileAccess.get_file_as_string("res://models/here.json"))
	get_tree().quit()
