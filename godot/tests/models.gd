extends Node
## Checks that every model in models/places.json loads, stands on the ground and is solid.
func _ready() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.traffic.set_enabled(false)
	main.crowd.set_enabled(false)
	main.car.player_controlled = false
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://models/places.json"))
	for n in d:
		if d[n].has("x"):
			main.world.south.load_now(Vector3(d[n].x, 10, d[n].z))
			main.car.place(Transform3D(Basis(), Vector3(d[n].x + 25, 30, d[n].z)))
			for i in 90:
				await get_tree().physics_frame
			var m: Node3D = main.get_node("Mods").placed.get(n)
			var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(m.global_position + Vector3(30, 2, 0), m.global_position + Vector3.UP * 2, 2)) if m else {}
			print("MODEL ", n, " placed ", m != null, " at ", m.global_position if m else null, " solid ", not hit.is_empty())
		else:
			print("MODEL ", n, " car ", main.get_node("Mods").placed.has(n))
	get_tree().quit()
