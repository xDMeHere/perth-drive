class_name RemoteCar
extends TrafficCar
## A car that is driven on somebody else's computer: a friend, their police, or the shared traffic.

const BODIES := ["res://car/car_body.glb", "res://car/sedan_body.glb", "res://car/van_body.glb", "res://car/police_body.glb", "res://car/sport_body.glb", "res://car/ute_body.glb"]
enum {HATCH, SEDAN, VAN, POLICE, SPORT, UTE}

var peer := 0                 # whose car it is, for a friend's own car
var key := 0
var kind := 0
var chasing := false
var net := Puppet.new()
var _lights: Array[OmniLight3D] = []
var _sound: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D


func build(k: int, colour: Color) -> void:
	kind = clampi(k, 0, 5)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.3
	paint.metallic = 0.3
	paint.clearcoat_enabled = true
	patrol = kind == POLICE
	setup(load(BODIES[kind]), preload("res://car/car_wheel.glb"), paint, 2.0 if kind == VAN else 1.45)


func velocity() -> Vector3:
	return net.vel


func set_horn(on: bool) -> void:
	if on and _horn == null:
		_horn = _player("horn", 9.0)
	if _horn and _horn.playing != on:
		_horn.playing = on


func set_chasing(on: bool) -> void:
	chasing = on
	if on and _sound == null:
		_sound = _player("siren", 14.0)
		_sound.volume_db = -6.0
		for i in 2:
			var l := OmniLight3D.new()
			l.position = Vector3(0.45 if i else -0.45, 1.75, -0.1)
			l.light_color = Color(0.1, 0.25, 1) if i else Color(1, 0.08, 0.05)
			l.omni_range = 16.0
			add_child(l)
			_lights.append(l)
	if _sound and kind == POLICE and _sound.playing != on:
		_sound.playing = on


func engine_sound() -> void:
	_sound = _player("engine", 7.0)
	_sound.volume_db = -12.0
	_sound.play()


func _player(n: String, size: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://sound/%s.wav" % n)
	a.unit_size = size
	a.max_distance = 400.0
	add_child(a)
	return a


func _physics_process(delta: float) -> void:
	net.follow(self, delta)
	speed = net.vel.dot(global_basis.z)
	turn_wheels(delta, steer)


func _process(_delta: float) -> void:
	for i in _lights.size():
		_lights[i].light_energy = 5.0 if chasing and fposmod(Time.get_ticks_msec() * 0.0024 + i * 0.5, 1.0) < 0.5 else 0.0
	if kind == SPORT and _sound:
		_sound.pitch_scale = 0.8 + fposmod(absf(speed) / 16.0, 1.0) * 1.6 + absf(speed) * 0.008


## Glides towards the latest news about something, guessing ahead between messages.
class Puppet:
	var pos := Vector3.ZERO
	var rot := Quaternion.IDENTITY
	var vel := Vector3.ZERO
	var age := 0.0
	var fresh := true

	func heard(p: Vector3, r: Quaternion, v: Vector3) -> void:
		pos = p
		rot = r.normalized() if r.length_squared() > 0.01 else Quaternion.IDENTITY
		vel = v.limit_length(120.0)
		age = 0.0

	func follow(n: Node3D, delta: float) -> void:
		age += delta
		var goal := pos + vel * minf(age, 0.35)
		if fresh or n.global_position.distance_to(goal) > 14.0:
			fresh = false
			n.global_transform = Transform3D(Basis(rot), goal)
			n.reset_physics_interpolation()
			return
		if age > 0.35:
			vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
		var w := 1.0 - exp(-10.0 * delta)
		n.global_transform = Transform3D(Basis(n.global_basis.get_rotation_quaternion().slerp(rot, w)), (n.global_position + vel * delta).lerp(goal, w))
