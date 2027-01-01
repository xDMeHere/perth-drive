extends Node3D
## Time of day, weather, lit windows, water, street lamps and traffic lights.

signal night_changed(on: bool)

const LAMP_LIGHTS := 28
const WEATHER := ["Clear", "Cloudy", "Rain"]

## Hours on the clock, 0 to 24. The sun crosses the northern sky, as it does in Perth.
@export var hour := 10.5
## Game hours that pass in one real minute. 0 stops the clock.
@export var pace := 0.5
@export var changing_weather := true

var night := false
var weather := 0
var cloud := 0.25
var rain := 0.0
var wet := 0.0

var _facades: Array[StandardMaterial3D] = []
var _lamp_heads: Array[StandardMaterial3D] = []
var _wet: Array = []     # [material, dry roughness, dry colour]
var _lights: Array[SpotLight3D] = []
var _timer := 0.0
var _sky_timer := 0.0
var _weather_left := 300.0
var _drift := Vector2.ZERO
var _glow: StandardMaterial3D = preload("res://nature/glow.tres")
var _sky := ShaderMaterial.new()
var _rain := GPUParticles3D.new()
var _rain_sound := AudioStreamPlayer.new()

@onready var south: Streamer = $South
@onready var sun: DirectionalLight3D = $Sun
@onready var env: Environment = $WorldEnvironment.environment


func _ready() -> void:
	_sky.shader = preload("res://map/sky.gdshader")
	env.sky.sky_material = _sky
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	var seen := {}
	var swap := {}
	for mi: MeshInstance3D in $City.find_children("*", "MeshInstance3D", true, false) + $Backdrop.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "Water":
			mi.material_override = preload("res://map/water.tres")
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if swap.has(m):
				mi.mesh.surface_set_material(i, swap[m])
			if m == null or seen.has(m):
				continue
			seen[m] = true
			var n := m.resource_name
			if n == "LampHead":
				m.emission_enabled = true
				m.emission = Color(1.0, 0.85, 0.62)
				_lamp_heads.append(m)
			elif n.begins_with("Road_") or n.begins_with("Asphalt") or n == "Paving":
				_wet.append([m, m.roughness, m.albedo_color])
			elif (n.begins_with("Facade_") or n.begins_with("L_landmark_")) and Fronts.KINDS.has(n.get_slice("_", n.get_slice_count("_") - 1)):
				swap[m] = _front(m, n.get_slice("_", n.get_slice_count("_") - 1), n.begins_with("Facade_"))
				mi.mesh.surface_set_material(i, swap[m])
			elif n == "Urban":
				swap[m] = load("res://map/urban.tres")
				mi.mesh.surface_set_material(i, swap[m])
			elif n.begins_with("Facade_") or n.begins_with("L_landmark_"):
				var tex := "res://map/night/night_%s.png" % n.get_slice("_", n.get_slice_count("_") - 1)
				if ResourceLoader.exists(tex):
					m.emission_texture = load(tex)
					m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					m.emission = Color.WHITE
					_facades.append(m)
	for i in LAMP_LIGHTS:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.58)
		l.light_energy = 14.0
		l.spot_range = 24.0
		l.spot_angle = 68.0
		l.rotation_degrees.x = -90
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(l)
		_lights.append(l)
	_make_rain()
	_show_sky(0.0)


func _front(was: StandardMaterial3D, kind: String, painted: bool) -> ShaderMaterial:
	var f: Array = Fronts.KINDS[kind]
	var m := ShaderMaterial.new()
	m.shader = preload("res://map/facade.gdshader")
	m.set_shader_parameter("cell", Vector2(f[0], f[1]))
	m.set_shader_parameter("solid", Vector2(f[2], f[3]))
	m.set_shader_parameter("mirror", f[4])
	m.set_shader_parameter("shop", kind == "shop")
	m.set_shader_parameter("homes", kind in ["resi", "house"])
	m.set_shader_parameter("tinted", painted)
	if not painted and was.albedo_texture:
		# The landmark's own wall and glass colours, read from its old picture.
		var img := was.albedo_texture.get_image()
		if img.is_compressed():
			img.decompress()
		var light := []
		for k in 400:
			light.append(img.get_pixel((k * 37) % img.get_width(), (k * 101) % img.get_height()))
		light.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
		var inv: bool = f[2] + f[3] < 0.25   # mostly glass
		var wall: Color = light[392 if inv else 340]
		var glass: Color = light[200 if inv else 60]
		if glass.get_luminance() > wall.get_luminance():
			wall = light[30]
		m.set_shader_parameter("wall", wall)
		m.set_shader_parameter("glass", glass)
	return m


func _make_rain() -> void:
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16, 0.5, 16)
	p.direction = Vector3(0.06, -1, 0.03)
	p.spread = 1.5
	p.initial_velocity_min = 17.0
	p.initial_velocity_max = 21.0
	p.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.88, 0.22)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 6.0
	q.material = m
	_rain.process_material = p
	_rain.draw_pass_1 = q
	_rain.amount = 3500
	_rain.lifetime = 0.85
	_rain.emitting = false
	_rain.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 40, 60))
	_rain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_rain)
	_rain_sound.stream = load("res://sound/rain.wav")
	_rain_sound.volume_db = -80.0
	add_child(_rain_sound)


## Jump to the middle of the night or the day.
func set_night(on: bool) -> void:
	hour = 21.0 if on else 10.5
	_show_sky(0.0)


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_show_sky(0.0)


## 0 clear, 1 cloudy, 2 rain. With `now`, without waiting for the clouds to roll in.
func set_weather(w: int, now := false) -> void:
	weather = clampi(w, 0, 2)
	_weather_left = randf_range(240.0, 540.0)
	if now:
		cloud = [0.25, 0.8, 1.0][weather]
		rain = 1.0 if weather == 2 else 0.0
		wet = rain
		_show_sky(0.0)


func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]


func _show_sky(delta: float) -> void:
	# Sunrise about 5:45, sunset about 18:15, highest at noon in the north.
	var a := (hour - 12.0) / 12.5 * PI
	var dir := Vector3(-sin(a), cos(a) * 0.9 + 0.02, -cos(a) * 0.5 - 0.12).normalized()
	var day := smoothstep(-0.09, 0.16, dir.y)
	var dusk := smoothstep(-0.22, 0.02, dir.y) * (1.0 - smoothstep(0.04, 0.42, dir.y)) * (1.0 - cloud * 0.55)
	var dark := 1.0 - day
	var dull := smoothstep(0.5, 1.0, cloud)
	var top := Color(0.008, 0.014, 0.04).lerp(Color(0.13, 0.33, 0.68).lerp(Color(0.36, 0.41, 0.47), dull), day)
	var hor := Color(0.07, 0.065, 0.085).lerp(Color(0.60, 0.73, 0.86).lerp(Color(0.54, 0.58, 0.62), dull), day)
	hor = hor.lerp(Color(0.95, 0.55, 0.32), dusk * 0.5)
	_drift += Vector2(0.0022, 0.0009) * delta * (1.0 + cloud)
	for p in {top = top, horizon = hor, sun_dir = dir, dusk = dusk, dark = dark, cover = cloud, drift = _drift, glow = Color(1.0, 0.48, 0.2)}:
		_sky.set_shader_parameter(p, {top = top, horizon = hor, sun_dir = dir, dusk = dusk, dark = dark, cover = cloud, drift = _drift, glow = Color(1.0, 0.48, 0.2)}[p])
	# One light does both jobs: it fades out at dusk and comes back as the moon.
	var moon := dir.y < -0.05
	var from := Vector3(0.45, 0.62, -0.5).normalized() if moon else Vector3(dir.x, maxf(dir.y, 0.035), dir.z).normalized()
	sun.look_at_from_position(Vector3.ZERO, -from)
	sun.light_energy = (0.16 * smoothstep(-0.05, -0.2, dir.y) if moon else 1.3 * smoothstep(-0.05, 0.22, dir.y)) * (1.0 - dull * 0.82)
	sun.light_color = Color(0.6, 0.7, 1.0) if moon else Color(1.0, 0.95, 0.87).lerp(Color(1.0, 0.56, 0.28), clampf(dusk * 1.15, 0.0, 1.0))
	sun.light_specular = 0.35
	sun.shadow_blur = lerpf(1.0, 3.0, dull)
	sun.shadow_opacity = lerpf(1.0, 0.55, dull)
	env.fog_light_color = hor * 0.95
	env.fog_depth_begin = lerpf(900.0, 60.0, rain)
	env.fog_depth_end = lerpf(26000.0, 4200.0, rain)
	env.ambient_light_color = Color(0.1, 0.115, 0.17).lerp(Color(0.74, 0.74, 0.72).lerp(Color(0.82, 0.72, 0.68), dusk * 0.5), day)
	env.ambient_light_energy = lerpf(1.7, 0.75, day)
	var lit := 1.0 - smoothstep(0.35, 0.75, day * (1.0 - dull * 0.35))
	RenderingServer.global_shader_parameter_set("night", lit)
	RenderingServer.global_shader_parameter_set("wet", wet)
	for m in _facades:
		m.emission_enabled = lit > 0.02
		m.emission_energy_multiplier = 0.55 * lit
	_glow.emission_energy_multiplier = 7.0 * lit
	for m in _lamp_heads:
		m.emission_energy_multiplier = 7.0 * lit
	for w in _wet:
		w[0].roughness = lerpf(w[1], 0.22, wet * 0.85)
		w[0].albedo_color = (w[2] as Color).darkened(0.32 * wet)
	var was := night
	night = lit > 0.5
	if night != was:
		for l in _lights:
			l.visible = night
		_timer = 0.0
		night_changed.emit(night)


func _process(delta: float) -> void:
	hour = fposmod(hour + pace * delta / 60.0, 24.0)
	_weather_left -= delta
	if changing_weather and _weather_left < 0.0:
		var r := randf()
		set_weather(0 if r < 0.6 else 1 if r < 0.82 else 2)
	cloud = move_toward(cloud, [0.25, 0.8, 1.0][weather], delta * 0.03)
	rain = move_toward(rain, 1.0 if weather == 2 and cloud > 0.9 else 0.0, delta * 0.12)
	wet = move_toward(wet, 1.0 if rain > 0.3 else 0.0, delta * (0.06 if rain > 0.3 else 0.008))
	_sky_timer -= delta
	if _sky_timer <= 0.0:
		_sky_timer = 0.5
		_show_sky(0.5)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var f := -cam.global_basis.z
		_rain.global_position = cam.global_position + Vector3(f.x * 9.0, 9.0, f.z * 9.0)
	_rain.emitting = rain > 0.05
	_rain.amount_ratio = rain
	_rain_sound.volume_db = linear_to_db(maxf(rain * 0.3, 0.0001))
	if (rain > 0.02) != _rain_sound.playing:
		_rain_sound.playing = rain > 0.02
	_timer -= delta
	if night and _timer <= 0.0:
		_timer = 0.25
		_move_lamps()


func _move_lamps() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position - cam.global_basis.z * 35.0
	var near := south.lamps_near(at, 150.0)
	for p in MapData.lamps:
		var d := p.distance_squared_to(at)
		if d < 22500.0:
			near.append([d, p])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in _lights.size():
		_lights[i].visible = i < near.size()
		if i < near.size():
			_lights[i].global_position = near[i][1]
