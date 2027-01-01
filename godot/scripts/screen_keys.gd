class_name ScreenKeys
extends Node
## Keys that must work while the game is paused: closing screens and full screen.

var main: Node3D


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("full_screen"):
		main.menu.set_full(not main.menu.full)
		get_viewport().set_input_as_handled()
		return
	var back := e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause")
	if main.photo.on:
		return
	if main.menu.visible:
		if back:
			main.menu.back()
		get_viewport().set_input_as_handled()
	elif main.phone.visible:
		if back or e.is_action_pressed("jobs") or e.is_action_pressed("garage"):
			main.phone.close()
		get_viewport().set_input_as_handled()
	elif main.big_map.visible:
		if back or e.is_action_pressed("open_map"):
			main.big_map.close()
		get_viewport().set_input_as_handled()
