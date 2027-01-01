extends Camera3D
## Follows the player's car or the player on foot, and stays out of walls. Move the mouse to look around.

@export var car: PerthCar
@export var smoothness := 6.0
@export var mouse_speed := 0.0028

const VIEWS := [[6.2, 2.1], [10.5, 3.8], [0.0, 0.0]]  # distance behind, height

var view := 0
var hero: Walker
var on_foot := false
var yaw := 0.0              # on foot: where the camera looks; driving: offset from behind the car
var pitch := 0.12
var _dir := Vector3.BACK
var _idle := 0.0
var _kick := 0.0
var invert := false
var title := false           # the slow view behind the title screen
var _title_time := 0.0


func snap() -> void:
	_dir = _flat((hero if on_foot else car).global_basis.z)
	yaw = atan2(_dir.x, _dir.z) if on_foot else 0.0
	pitch = 0.12
	_follow(1.0, 0.0)


func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.05 else _dir


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * mouse_speed
		pitch = clampf(pitch + e.relative.y * mouse_speed * (-1.0 if invert else 1.0), -0.5, 1.1)
		_idle = 0.0


func _process(delta: float) -> void:
	if title:
		_title_time += delta
		var a := sin(_title_time * 0.035) * 0.55
		fov = 48.0
		look_at_from_position(Vector3(-60.0 + sin(a) * 1250.0, 34.0 + 10.0 * sin(_title_time * 0.05), -150.0 + cos(a) * 1120.0), Vector3(-260, 92, -200))
		return
	if Input.is_action_just_pressed("change_camera"):
		view = (view + 1) % VIEWS.size()
	_idle += delta
	_follow(1.0 - exp(-smoothness * delta), delta)


func _follow(weight: float, delta: float) -> void:
	if on_foot:
		_on_foot(weight)
		return
	var t := car.get_global_transform_interpolated() if car.is_inside_tree() else car.transform
	var kmh := car.speed() * 3.6
	fov = lerpf(fov, clampf(64.0 + kmh * 0.10, 64.0, 94.0), weight)
	if view == 2:
		global_transform = Transform3D(t.basis * Basis(Vector3.UP, PI), t * Vector3(0, 1.0, 0.72))
		return
	# After a few seconds without the mouse, swing back behind the car.
	if _idle > 1.6 and absf(kmh) > 8.0:
		yaw = lerp_angle(yaw, 0.0, 1.0 - exp(-3.0 * delta))
		pitch = lerpf(pitch, 0.12, 1.0 - exp(-3.0 * delta))
	# In a slide, look where the car is going rather than where it points.
	var heading := _flat(t.basis.z)
	var v := _flat(car.linear_velocity)
	if car.linear_velocity.length() > 6.0 and v.dot(heading) > 0.1:
		heading = (heading + v * 0.9).normalized()
	_dir = _dir.slerp(heading, weight).normalized() if _dir.dot(heading) > -0.99 else heading
	var d := _dir.rotated(Vector3.UP, yaw)
	var far: float = VIEWS[view][0] + clampf(kmh * 0.006, 0.0, 1.8)
	var pivot := t.origin + Vector3.UP * 1.3
	var want: Vector3 = t.origin - d * far * cos(pitch - 0.12) + Vector3.UP * (VIEWS[view][1] + far * sin(pitch - 0.12))
	_place(pivot, want, t.origin + Vector3.UP * 1.1 + d * 3.0)
	if kmh > 170.0:  # a little shake at very high speed
		var s := (kmh - 170.0) / 130.0 * 0.006
		rotate_object_local(Vector3.RIGHT, randf_range(-s, s))
		rotate_object_local(Vector3.UP, randf_range(-s, s))


func _on_foot(weight: float) -> void:
	var t := hero.get_global_transform_interpolated() if hero.is_inside_tree() else hero.transform
	fov = lerpf(fov, 62.0 + hero.speed() * 1.2, weight)
	var d := Vector3(sin(yaw), 0, cos(yaw))
	var pivot := t.origin + Vector3.UP * 1.62
	var far: float = [3.4, 5.5, 1.9][view]
	var right := Vector3(-d.z, 0, d.x)
	var want := pivot - (d * cos(pitch) - Vector3.UP * sin(pitch)) * far + right * 0.45
	_place(pivot, want, pivot + right * 0.45 + (d * cos(pitch) - Vector3.UP * sin(pitch)) * 4.0)


func _place(pivot: Vector3, want: Vector3, look: Vector3) -> void:
	if not is_inside_tree():
		return
	var q := PhysicsRayQueryParameters3D.create(pivot, want, 3)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		want = pivot.lerp(hit.position, 0.88)
	look_at_from_position(want, look)
