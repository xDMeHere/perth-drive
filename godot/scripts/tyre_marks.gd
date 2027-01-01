extends Node3D
## Smoke and black marks from the player's tyres when they slide.

const MARKS := 700

@onready var car: PerthCar = get_parent()
var _smoke: Array[GPUParticles3D] = []
var _marks := MultiMeshInstance3D.new()
var _next := 0
var _last: Dictionary = {}


func _ready() -> void:
	if not car.is_node_ready():
		await car.ready
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(0.2, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.01, 0.01, 0.01, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	q.material = m
	mm.mesh = q
	mm.instance_count = MARKS
	for i in MARKS:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -100, 0)))
	_marks.multimesh = mm
	_marks.top_level = true
	_marks.custom_aabb = AABB(Vector3(-20000, -100, -20000), Vector3(40000, 400, 40000))
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marks)
	_marks.global_transform = Transform3D()
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = Gradient.new()
	tex.gradient.set_color(0, Color(1, 1, 1, 1))
	tex.gradient.set_color(1, Color(1, 1, 1, 0))
	for w in car.rear:
		var p := GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 50.0
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.4
		pm.gravity = Vector3(0, 0.5, 0)
		pm.damping_min = 0.5
		pm.damping_max = 1.0
		pm.scale_min = 0.7
		pm.scale_max = 1.4
		var grow := CurveTexture.new()
		grow.curve = Curve.new()
		grow.curve.add_point(Vector2(0, 0.25))
		grow.curve.add_point(Vector2(1, 1))
		pm.scale_curve = grow
		var fade := GradientTexture1D.new()
		fade.gradient = Gradient.new()
		fade.gradient.set_color(0, Color(0.85, 0.85, 0.87, 0.2))
		fade.gradient.set_color(1, Color(0.85, 0.85, 0.87, 0.0))
		pm.color_ramp = fade
		var quad := QuadMesh.new()
		quad.size = Vector2(2.3, 2.3)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = tex
		sm.vertex_color_use_as_albedo = true
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.roughness = 1.0
		sm.proximity_fade_enabled = true
		sm.proximity_fade_distance = 0.6
		quad.material = sm
		p.process_material = pm
		p.draw_pass_1 = quad
		p.amount = 70
		p.lifetime = 1.5
		p.emitting = false
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 20, 80))
		add_child(p)
		p.position = w.position - Vector3.UP * 0.3
		_smoke.append(p)


func sliding() -> float:
	if car.wheels_on_ground() < 2 or car.linear_velocity.length() < 4.0:
		return 0.0
	var v := car.global_basis.inverse() * car.linear_velocity
	return clampf((absf(atan2(v.x, maxf(absf(v.z), 2.0))) - 0.14) * 3.0, 0.0, 1.0)


func _physics_process(_delta: float) -> void:
	var s := sliding()
	for i in _smoke.size():
		var w: VehicleWheel3D = car.rear[i]
		var on := s > 0.1 and w.is_in_contact()
		_smoke[i].emitting = on and s > 0.2
		_smoke[i].amount_ratio = maxf(s, 0.1)
		if not on:
			_last.erase(i)
			continue
		var p := w.get_contact_point() + w.get_contact_normal() * 0.012
		if not _last.has(i):
			_last[i] = p
			continue
		var d: Vector3 = p - _last[i]
		if d.length() < 0.35:
			continue
		if d.length() < 4.0:
			var n := w.get_contact_normal()
			var x := n.cross(d.normalized()).normalized()
			_marks.multimesh.set_instance_transform(_next, Transform3D(Basis(x, n, d * 1.08), (p + _last[i]) * 0.5))
			_next = (_next + 1) % MARKS
		_last[i] = p
