class_name Walker
extends CharacterBody3D
## Someone who walks with real physics: the player on foot, and police officers.

var person := Person.new()
var goal := Vector3.ZERO      # wanted ground velocity
var side := 1.0              # which way round obstacles
var stuck := 0.0
var turn_to := Vector3.ZERO   # look this way when standing still


func setup(rng: RandomNumberGenerator, officer := false, hero := false) -> void:
	collision_layer = 8
	collision_mask = 7
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(52)
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	cs.shape.radius = 0.28
	cs.shape.height = 1.7
	cs.position.y = 0.87
	add_child(cs)
	add_child(person)
	person.setup(rng, officer, hero)


func speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func place(p: Vector3, dir: Vector3) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p)
	velocity = Vector3.ZERO
	goal = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(goal, delta * (18.0 if goal else 24.0))
	var fall := velocity.y - 18.0 * delta if not is_on_floor() else minf(velocity.y, 0.0) if velocity.y <= 0.0 else velocity.y
	velocity = Vector3(flat.x, fall, flat.z)
	move_and_slide()
	var look := flat if flat.length() > 0.4 else turn_to
	if look.length_squared() > 0.01:
		global_basis = Basis(Vector3.UP, lerp_angle(global_basis.get_euler().y, atan2(look.x, look.z), 1.0 - exp(-11.0 * delta)))


func _process(delta: float) -> void:
	person.animate(delta, speed())
