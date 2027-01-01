extends Node
## Starts the game, or with -- --server a server that needs no window:  PerthDrive --headless -- --server [--port=24560] [--router]


func _ready() -> void:
	if "--server" in OS.get_cmdline_user_args():
		var root := Node.new()
		root.name = "Main"          # the same place in the tree as in the game, so messages find each other
		var net := ServerNet.new()
		net.name = "Net"
		root.add_child(net)
		get_tree().root.add_child.call_deferred(root)
		queue_free()
	else:
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
