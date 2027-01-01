class_name CarDamage
extends Node3D
## Crashes cost the car health, dent its body where it was hit, and make it smoke and lose power.

signal hurt(amount: float)
signal wrecked

var car: PerthCar
var health := 100.0
var immune := 0.0
var _was := Vector3.ZERO
var _smoke := GPUParticles3D.new()
var _dents := 0


func _ready() -> void:
	car = get_parent()
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_min = 0.6
	p.scale_max = 1.5
	var grow := CurveTexture.new()
	grow.curve = Curve.new()
	grow.curve.add_point(Vector2(0, 0.25))
	grow.curve.add_point(Vector2(1, 1.0))
	p.scale_curve = grow
	var fade := GradientTexture1D.new()
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(1, 1, 1, 0.5))
	fade.gradient.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	m.albedo_color = Color(0.35, 0.35, 0.36)
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	q.material = m
	_smoke.process_material = p
	_smoke.draw_pass_1 = q
	_smoke.amount = 28
	_smoke.lifetime = 1.8
	_smoke.position = Vector3(0, 0.85, 1.5)
	_smoke.emitting = false
	add_child(_smoke)


func set_health(h: float) -> void:
	health = clampf(h, 0.0, 100.0)
	_show()


func repair() -> void:
	health = 100.0
	car.undent()
	_dents = 0
	_show()


func _show() -> void:
	_smoke.emitting = health < 38.0
	(_smoke.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(0.45, 0.45, 0.46) if health > 15.0 else Color(0.06, 0.06, 0.06)
	# Full power down to half health, then a limp home.
	car.vigour = lerpf(0.4, 1.0, clampf(health / 50.0, 0.0, 1.0))


## After being put somewhere else, the sudden change of speed is not a crash.
func forgive() -> void:
	immune = 0.5


func _physics_process(delta: float) -> void:
	var v := car.linear_velocity
	var change := v - _was
	_was = v
	immune = maxf(immune - delta, 0.0)
	change.y *= 0.4      # landings are softer than walls
	var hit := change.length()
	if immune > 0.0 or hit < 3.2 or hit > 130.0:
		return
	immune = 0.25
	var cost := pow(hit - 2.4, 1.25) * 1.0 / car.toughness
	var before := health
	health = maxf(health - cost, 0.0)
	if hit > 5.0 and _dents < 14:
		_dents += 1
		car.dent(car.global_basis.inverse() * -change.normalized(), clampf(hit * 0.011, 0.05, 0.22))
	_show()
	hurt.emit(before - health)
	if health <= 0.0 and before > 0.0:
		wrecked.emit()
