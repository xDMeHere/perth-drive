extends Node3D
## Engine, wind, tyres, horn and crashes for the player's car.

@onready var car: PerthCar = get_parent()
var _p: Dictionary = {}
var _gear := 1
var _was := Vector3.ZERO
const GEARS := [0.0, 55.0, 95.0, 140.0, 190.0, 245.0, 320.0]


func _ready() -> void:
	for n in ["engine", "wind", "skid", "horn", "crash"]:
		var a := AudioStreamPlayer3D.new()
		a.stream = load("res://sound/%s.wav" % n)
		a.unit_size = 9.0
		a.volume_db = -80.0 if n != "crash" else -4.0
		add_child(a)
		_p[n] = a
		if n != "crash" and n != "horn":
			a.play()
	_p.horn.volume_db = -6.0


func gear() -> int:
	return _gear


func _physics_process(_delta: float) -> void:
	# A sudden change of speed is a crash.
	var hit := (car.linear_velocity - _was).length()
	if hit > 4.0 and hit < 120.0 and _was.length() > 3.0 and not _p.crash.playing:
		_p.crash.volume_db = clampf(-14.0 + hit, -12.0, 2.0)
		_p.crash.pitch_scale = randf_range(0.85, 1.15)
		_p.crash.play()
	_was = car.linear_velocity


func _process(delta: float) -> void:
	var kmh := absf(car.speed()) * 3.6
	while _gear < 6 and kmh > GEARS[_gear] * 0.98:
		_gear += 1
	while _gear > 1 and kmh < GEARS[_gear - 1] * 0.8:
		_gear -= 1
	var rev := clampf(kmh / GEARS[_gear], 0.12, 1.05)
	var gas := maxf(car.throttle, 0.0) if car.player_controlled else 0.0
	_p.engine.pitch_scale = lerpf(_p.engine.pitch_scale, 0.75 + rev * 3.1, 1.0 - exp(-10.0 * delta))
	_p.engine.volume_db = linear_to_db(0.10 + 0.22 * gas + 0.10 * rev) if car.player_controlled else -80.0
	_p.wind.volume_db = linear_to_db(clampf((kmh - 50.0) / 260.0, 0.0001, 0.5))
	_p.wind.pitch_scale = 0.8 + kmh / 400.0
	var local := car.global_basis.inverse() * car.linear_velocity
	var slip := clampf((absf(atan2(local.x, maxf(absf(local.z), 3.0))) - 0.12) * 2.2, 0.0, 1.0) if car.wheels_on_ground() > 1 and car.linear_velocity.length() > 3.0 else 0.0
	_p.skid.volume_db = linear_to_db(clampf(slip * 0.4, 0.0001, 0.4))
	_p.skid.pitch_scale = 0.9 + 0.2 * slip
	var horn := car.player_controlled and Input.is_action_pressed("horn")
	if horn != _p.horn.playing:
		_p.horn.playing = horn
