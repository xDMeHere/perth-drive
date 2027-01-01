class_name TrafficCar
extends RigidBody3D
## One computer-driven car. Traffic steers it along a lane; once hit by the player it becomes loose and tumbles.

const WHEELS := [Vector3(0.79, 0.34, 1.33), Vector3(-0.79, 0.34, 1.33), Vector3(0.79, 0.34, -1.33), Vector3(-0.79, 0.34, -1.33)]

# Route: lane points, the road node behind each one, and the last point passed
var pts := PackedVector3Array()
var ids := PackedInt32Array()
var at := 0
var along := 0.0        # metres past that point
var lane := 0.5          # 0 = left-most lane, 1 = right-most
var last_way := -1

var speed := 0.0
var cruise := 1.0        # personal taste in speed
var accel := 0.0
var yaw := 0.0
var steer := 0.0
var loose := false
var loose_time := 0.0
var still := 0.0         # seconds without moving
var waiting := 0.0       # seconds queued at a junction
var wait_for := -1       # junction it is queued at
var held: Dictionary = {}  # junction -> route through it
var blocker: Object = null
var phase := 0
var look := 0            # kind of car times ten plus colour, for friends' computers
var patrol := false      # a police car on an ordinary drive
var was_loose := false   # already reported as a crash
var braking := false

var _wheels: Array[Node3D] = []
var _tail_mesh: MeshInstance3D
var _tail_index := -1
var _spin := 0.0


func setup(body: PackedScene, wheel: PackedScene, paint: Material, height: float) -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	mass = 1400.0
	collision_layer = 4
	collision_mask = 7
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.45, 0)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.6
	for b in [[Vector3(1.72, 0.85, 4.25), 0.1], [Vector3(1.4, height - 0.9, 2.3), 0.9]]:
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = b[0]
		cs.position.y = b[1] + b[0].y * 0.5
		add_child(cs)
	var model := body.instantiate()
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 600.0
		for i in mi.mesh.get_surface_count():
			var n := mi.mesh.surface_get_material(i).resource_name
			if n == "Paint":
				mi.set_surface_override_material(i, paint)
			elif n == "TailLight":
				_tail_mesh = mi
				_tail_index = i
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = WHEELS[i]
		var w := wheel.instantiate()
		if i % 2:
			w.rotation.y = PI
		pivot.add_child(w)
		for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 180.0
		add_child(pivot)
		_wheels.append(pivot)


func set_tail(m: Material) -> void:
	if _tail_mesh:
		_tail_mesh.set_surface_override_material(_tail_index, m)


func set_head(m: Material) -> void:
	if _tail_mesh:
		for i in _tail_mesh.mesh.get_surface_count():
			if _tail_mesh.mesh.surface_get_material(i).resource_name == "HeadLight":
				_tail_mesh.set_surface_override_material(i, m)


func turn_wheels(delta: float, steer: float) -> void:
	_spin = fmod(_spin + speed * delta / 0.34, TAU)
	for i in 4:
		_wheels[i].rotation = Vector3(_spin, steer if i < 2 else 0.0, 0)


func velocity() -> Vector3:
	return linear_velocity if loose else global_basis.z * speed


## Knocked off its route: hand it over to the physics engine.
func knock() -> void:
	if loose:
		return
	loose = true
	loose_time = 0.0
	freeze = false
	linear_velocity = global_basis.z * speed
	angular_velocity = Vector3.ZERO
