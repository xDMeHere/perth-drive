extends Node
## Loads the models added with scripts/import_model.sh: solid scenery at a place on the map, or the player's car.

const FOLDER := "res://models/"
var placed: Dictionary = {}
var _waiting: Dictionary = {}
var _timer := 0.0


func _ready() -> void:
	if not FileAccess.file_exists(FOLDER + "places.json"):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "places.json"))
	if not d is Dictionary:
		push_warning("models/places.json could not be read")
		return
	for n: String in d:
		if not ResourceLoader.exists(FOLDER + n + ".glb"):
			continue
		if d[n].get("car", false):
			_as_car(n, d[n])
		elif d[n].has("x"):
			_waiting[n] = d[n]


func _as_car(n: String, e: Dictionary) -> void:
	var car: PerthCar = get_parent().get_node("Car")
	var model: Node3D = load(FOLDER + n + ".glb").instantiate()
	model.name = "Body"
	car.get_node("Body").free()
	car.add_child(model)
	model.rotation.y = deg_to_rad(e.get("turn", 0.0))
	placed[n] = model


## Scenery appears once the ground under it has streamed in.
func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or _waiting.is_empty():
		return
	_timer = 0.5
	var eye: Vector3 = get_parent().player().global_position
	for n: String in _waiting.keys():
		var e: Dictionary = _waiting[n]
		var p := Vector3(e.x, 0, e.z)
		if Vector2(p.x - eye.x, p.z - eye.z).length() > 700.0:
			continue
		var hit := get_parent().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 150.0, p - Vector3.UP * 30.0, 1)) as Dictionary
		if hit.is_empty():
			continue
		_waiting.erase(n)
		var model: Node3D = load(FOLDER + n + ".glb").instantiate()
		add_child(model)
		model.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(e.get("turn", 0.0))), hit.position)
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mi.create_trimesh_collision()
			for b in mi.get_children():
				if b is StaticBody3D:
					b.collision_layer = 2
					b.collision_mask = 0
		placed[n] = model


## P in the game: remember this spot for the next import.
static func mark(p: Vector3) -> bool:
	var f := FileAccess.open(FOLDER + "here.json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({x = p.x, z = p.z, lat = -31.957 - p.z / 110870.0, lon = 115.857 + p.x / 94512.0}))
	return true
