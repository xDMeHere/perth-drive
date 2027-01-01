class_name PerthCar
extends VehicleBody3D
## Arcade-leaning road car. The nose points along +Z. Tune the values below in the Inspector.

@export var player_controlled := true
@export_group("Engine and brakes")
@export var top_speed_kmh := 300.0
@export var reverse_speed_kmh := 35.0
## Strongest push from each of the four driven wheels, in newtons.
@export var wheel_force := 2700.0
## Engine power in kW; limits acceleration once moving.
@export var power_kw := 480.0
@export var brake_strength := 90.0
## Rear brakes while the handbrake is on. Low enough that the wheels keep turning and the slide can be steered.
@export var handbrake_strength := 14.0
@export_group("Steering")
@export var max_steer_deg := 34.0
## Hardest cornering (m/s²) the steering will ask for, so that it calms down at speed.
@export var cornering := 13.0
@export var cornering_at_top_speed := 7.0
@export var steer_speed := 4.2
## How firmly the car is held to the line you steer.
@export var stability := 7.0
@export_group("Grip")
@export var grip := 3.0
@export var handbrake_rear_grip := 0.85
## Fastest spin of a handbrake slide, in radians per second.
@export var drift_turn := 1.9
## Seconds for the rear tyres to bite again after a slide.
@export var recovery := 0.7
## Extra push onto the road, which grows with speed.
@export var downforce := 1.1

# Set by the player's input, or directly by another script (see tests/autodrive.gd).
var throttle := 0.0   # -1 to 1; negative brakes, then reverses
var steer := 0.0      # -1 left to 1 right
var handbrake := false

## Grip left on the road: 1 dry, less when wet.
var road := 1.0
var drift := 0.0      # 0 gripping to 1 sliding
var kind := "swan"    # which car from GarageCars this is
var vigour := 1.0     # engine power left after damage
var toughness := 1.0
var paint_colour := Color(0.50, 0.02, 0.015)

var _headlights: Array[Light3D] = []
var _tail: StandardMaterial3D
var _lights_on := false
var _flipped := 0.0

@onready var front: Array[VehicleWheel3D] = [$FrontLeft, $FrontRight]
@onready var rear: Array[VehicleWheel3D] = [$RearLeft, $RearRight]


func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.3
	for l in find_children("*", "SpotLight3D", true, false):
		_headlights.append(l)
	_find_tail()
	set_lights(false)


func _find_tail() -> void:
	for mi: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m and m.resource_name == "TailLight":
				_tail = m.duplicate()
				_tail.emission_enabled = true
				_tail.emission = Color(1, 0.03, 0.02)
				mi.set_surface_override_material(i, _tail)


## Changes the body and its colour. The collision shape grows to the new roof height.
func wear(body: PackedScene, colour: Color, roof: float) -> void:
	paint_colour = colour
	var old := $Body
	remove_child(old)
	old.free()
	var b: Node3D = body.instantiate()
	b.name = "Body"
	add_child(b)
	var m := StandardMaterial3D.new()
	m.resource_name = "Paint"
	m.albedo_color = colour
	m.roughness = 0.24
	m.metallic = 0.4
	m.clearcoat_enabled = true
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i).resource_name == "Paint":
				mi.set_surface_override_material(i, m)
	_find_tail()
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for p: Vector3 in HULL:
		pts.append(Vector3(p.x, p.y + maxf(roof - 1.19, 0.0) if p.y > 1.0 else p.y, p.z))
	hull.points = pts
	$Hull.shape = hull


const HULL := [Vector3(-0.84, 0.5, 2.12), Vector3(-0.84, 0.34, 1.75), Vector3(-0.84, 0.34, -1.75), Vector3(-0.84, 0.5, -2.12), Vector3(-0.84, 0.78, 2.12), Vector3(-0.84, 0.95, -2.12), Vector3(-0.84, 0.8, 0.95), Vector3(0.84, 0.5, 2.12), Vector3(0.84, 0.34, 1.75), Vector3(0.84, 0.34, -1.75), Vector3(0.84, 0.5, -2.12), Vector3(0.84, 0.78, 2.12), Vector3(0.84, 0.95, -2.12), Vector3(0.84, 0.8, 0.95), Vector3(-0.58, 1.19, 0.05), Vector3(-0.58, 1.17, -0.9), Vector3(0.58, 1.19, 0.05), Vector3(0.58, 1.17, -0.9)]


## Pushes in the bodywork on the side that was hit. `side` is in the car's own directions.
func dent(side: Vector3, depth: float) -> void:
	var at := Vector3(side.x * 0.9, 0.6, side.z * 2.1)
	if absf(side.x) > absf(side.z):
		at.z = randf_range(-1.2, 1.2)
	else:
		at.x = randf_range(-0.5, 0.5)
	for mi: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		var own := mi
		var m := ArrayMesh.new()
		var t := global_transform.affine_inverse() * own.global_transform
		var back := t.affine_inverse()
		for i in own.mesh.get_surface_count():
			var a := own.mesh.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for k in v.size():
				var p := t * v[k]
				var w := 1.0 - p.distance_to(at) / 1.05
				if w > 0.0:
					var crumple := 0.75 + 0.5 * sin(p.x * 17.0 + p.y * 23.0) * sin(p.z * 19.0)
					v[k] = back * (p - Vector3(side.x, 0.12, side.z) * depth * w * crumple)
			a[Mesh.ARRAY_VERTEX] = v
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			m.surface_set_material(i, own.mesh.surface_get_material(i))
		if not own.has_meta("whole"):
			own.set_meta("whole", own.mesh)
		var over := []
		for i in own.mesh.get_surface_count():
			over.append(own.get_surface_override_material(i))
		own.mesh = m
		for i in over.size():
			own.set_surface_override_material(i, over[i])


func undent() -> void:
	for mi: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("whole"):
			var over := []
			for i in mi.mesh.get_surface_count():
				over.append(mi.get_surface_override_material(i))
			mi.mesh = mi.get_meta("whole")
			mi.remove_meta("whole")
			for i in over.size():
				mi.set_surface_override_material(i, over[i])


func speed() -> float:
	return linear_velocity.dot(global_basis.z)


func wheels_on_ground() -> int:
	var n := 0
	for w in front + rear:
		n += int(w.is_in_contact())
	return n


func _physics_process(delta: float) -> void:
	if player_controlled:
		throttle = Input.get_axis("reverse", "accelerate")
		steer = Input.get_axis("steer_left", "steer_right")
		handbrake = Input.is_action_pressed("handbrake")
	var v := speed()
	var push := 0.0
	var stop := 0.0
	if throttle > 0.01:
		if v < -1.0:
			stop = brake_strength * throttle
		elif v * 3.6 < top_speed_kmh:
			push = throttle * vigour * minf(wheel_force, power_kw * 250.0 / maxf(v, 1.0))
	elif throttle < -0.01:
		if v > 1.0:
			stop = brake_strength * -throttle
		elif -v * 3.6 < reverse_speed_kmh:
			push = throttle * wheel_force * 0.6
	else:
		# Engine braking, and a parking brake so the car holds on hills.
		stop = 90.0 if absf(v) < 1.0 else 2.0
	# The handbrake lets the rear tyres slide; they bite again gradually so the car does not snap straight.
	var sliding := handbrake and absf(v) > 4.0
	drift = move_toward(drift, 1.0 if sliding else 0.0, delta * (7.0 if sliding else 1.0 / recovery))
	engine_force = push * (0.75 if sliding else 1.0)
	for w in front:
		w.brake = stop
		w.wheel_friction_slip = lerpf(grip, 1.5, drift) * road
	for w in rear:
		w.brake = maxf(stop * 0.7, (handbrake_strength if sliding else 90.0) if handbrake else 0.0)
		w.wheel_friction_slip = lerpf(grip, handbrake_rear_grip, drift) * road
	# Bicycle model: angle that gives the wanted sideways acceleration at this speed.
	var fast := clampf((absf(v) - 20.0) / 60.0, 0.0, 1.0)
	var side := lerpf(cornering, cornering_at_top_speed, fast) * road
	var limit := minf(deg_to_rad(max_steer_deg), atan(2.66 * side / maxf(v * v, 0.1)))
	var want := -steer * limit
	var local := global_basis.inverse() * linear_velocity
	if drift > 0.05 and v > 4.0:
		# Point the front wheels where the car is really going, so a slide can be held and caught.
		want = clampf(want + atan2(local.x, maxf(local.z, 4.0)) * drift * 0.8, -deg_to_rad(max_steer_deg), deg_to_rad(max_steer_deg))
	steering = move_toward(steering, want, steer_speed * delta * lerpf(1.0, 0.25, fast))
	var ground := wheels_on_ground()
	if ground > 0:
		# Anti-roll: keep the body level with the road under it.
		var normal := Vector3.ZERO
		for w in front + rear:
			if w.is_in_contact():
				normal += w.get_contact_normal()
		var axis := global_basis.z
		var roll := global_basis.y.cross(normal.normalized()).dot(axis)
		apply_torque(axis * (roll * 16.0 - angular_velocity.dot(axis) * 3.0) * 1400.0)
	_flipped = _flipped + delta if ground == 0 and global_basis.y.y < 0.45 and linear_velocity.length() < 6.0 else 0.0
	if _flipped > 1.5:
		_flipped = 0.0
		place(Transform3D(Basis(Vector3.UP, atan2(global_basis.z.x, global_basis.z.z)), global_position + Vector3.UP * 0.8))
	if ground > 1 and absf(v) > 3.0:
		# Stability control: nudge the turn rate towards what the steering asks for.
		var spin := angular_velocity.dot(global_basis.y)
		var line := v * tan(steering) / 2.66
		var slide := -steer * drift_turn * clampf(absf(v) / 12.0, 0.0, 1.0) * clampf(28.0 / maxf(absf(v), 1.0), 0.35, 1.0)
		var target := lerpf(line, slide if sliding else line, drift)
		var angle := atan2(local.x, maxf(absf(local.z), 1.0))
		if sliding:
			if signf(target) != signf(angle):
				target *= 1.0 - smoothstep(0.35, 0.75, absf(angle))  # far enough round already: do not spin out
				target += signf(angle) * maxf(absf(angle) - 0.75, 0.0) * 3.0
		else:
			target += angle * 2.6 * smoothstep(0.06, 0.3, absf(angle)) * clampf(absf(v) / 8.0, 0.0, 1.0)  # swing back into line
		apply_torque(global_basis.y * clampf((target - spin) * stability, -14.0, 14.0) * 1900.0)
		apply_central_force(-global_basis.y * downforce * v * v)
	elif ground == 0:
		# In the air: settle level instead of tumbling.
		apply_torque((global_basis.y.cross(Vector3.UP) * 5.0 - Vector3(angular_velocity.x, 0, angular_velocity.z) * 1.5) * 1400.0)
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.62)
	if _tail:
		_tail.emission_energy_multiplier = 4.0 if stop > 20.0 or handbrake else (1.0 if _lights_on else 0.0)


func set_lights(on: bool) -> void:
	_lights_on = on
	for l in _headlights:
		l.visible = on


func place(t: Transform3D) -> void:
	global_transform = t
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	if has_node("Damage"):
		$Damage.forgive()
	reset_physics_interpolation()
