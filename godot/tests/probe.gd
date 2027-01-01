extends Node
## Ground heights on a 1 m grid around places.  -- x,z x,z
func _ready() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	for a in OS.get_cmdline_user_args():
		var p := Vector3(float(a.get_slice(",", 0)), 0, float(a.get_slice(",", 1)))
		main.start_at(p)
		await get_tree().create_timer(1.0).timeout
		print("PROBE ", a)
		for dz in range(-6, 7):
			var s := ""
			for dx in range(-8, 9):
				var q := p + Vector3(dx, 0, dz)
				var h: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 28.3, q - Vector3.UP * 10.0, 1))
				s += "%6.2f%s" % [h.position.y if h else -99.0, str(h.get("shape", "-"))]
			print("PROBE ", s)
	get_tree().quit()
