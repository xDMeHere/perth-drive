class_name ServerNet
extends Net
## A server without a player: it passes messages between friends and keeps one clock, weather and set of traffic lights
## for everybody. Traffic and people are still run by one of the players on each street, so this needs very little power.

const SEATS := 8

var _hour := 10.5
var _weather := 0
var _weather_left := 300.0
var _mood := Vector3(0.25, 0.0, 0.0)    # cloud, rain, wet
var _clock := 0.0
var _since := 0.0
var _renew := 18000.0
var _asked_router := false


func _ready() -> void:
	super()
	Engine.max_fps = 30
	Engine.physics_ticks_per_second = 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = clampi(int(a.trim_prefix("--port=")), 1024, 65535)
		elif a == "--router":
			_asked_router = true
	if not host(SEATS):
		get_tree().quit(1)
		return
	_names = {}
	print("Perth Drive server, game version %s, UDP port %d, room for %d players. Press Ctrl+C to stop." % [VERSION, port, SEATS])
	if _asked_router:
		open_router()


func _physics_process(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_hour = fposmod(_hour + delta * 0.5 / 60.0, 24.0)
	_clock += delta
	_weather_left -= delta
	if _weather_left < 0.0:
		_weather = [0, 0, 0, 1, 1, 2].pick_random()
		_weather_left = randf_range(240.0, 540.0)
	var to: Vector3 = [Vector3(0.25, 0, 0), Vector3(0.8, 0, 0), Vector3(1, 1, 1)][_weather]
	_mood = _mood.move_toward(to, delta * 0.03)
	_since += delta
	if _since > 2.0:
		_since = 0.0
		_send_world()
	_renew -= delta
	if _asked_router and _renew < 0.0:   # the router forgets after six hours
		_renew = 18000.0
		open_router()


func _lead(_on: bool) -> void:
	pass


func _know(names: Dictionary) -> void:
	print("Playing now: ", ", ".join(names.values()) if names else "nobody")


func _gone(id: int) -> void:
	if _names.erase(id):
		_know(_names)


func _send_world() -> void:
	if multiplayer.get_peers():
		_world.rpc(PackedFloat32Array([_hour, _weather, _mood.x, _mood.y, _mood.z, _clock]))
