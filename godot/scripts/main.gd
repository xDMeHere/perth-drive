extends Node3D
## The game: driving, walking, and how the city and the police react.

const MODS := preload("res://scripts/mods.gd")

var place := 0
var on_foot := false
var hero := Walker.new()
var signals: Signals
var net := Net.new()
var menu: GameMenu
var nav := SatNav.new()
var big_map := BigMap.new()
var traffic_wanted := true
var _help_left := 25.0
var _car_was := Vector3.ZERO
var _street_timer := 0.0
var _last_hit := 0.0
var _busted := false
var _msg_time := 0.0
var career := Career.new()
var jobs := Jobs.new()
var damage := CarDamage.new()
var hud := GameHud.new()
var phone := Phone.new()
var radio := Radio.new()
var photo := PhotoMode.new()
var playing := false         # the real game, rather than a test that borrows it
var _closed := false
var _traffic_was := true
var _lesson_time := 0.0
var _last_place := 0.0
var _speed_was := Vector3.ZERO

@onready var car: PerthCar = $Car
@onready var camera: Camera3D = $ChaseCamera
@onready var world: Node3D = $World
@onready var traffic: Traffic = $Traffic
@onready var crowd: Crowd = $Crowd
@onready var police: Police = $Police


func _ready() -> void:
	playing = get_tree().current_scene == self
	Keys.add_extra()
	_make_buses()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	add_child(hero)
	hero.setup(rng, false, true)
	_show_hero(false)
	$HUD/Minimap.target = car
	$HUD/Minimap.traffic = traffic
	$HUD/Minimap.police = police
	traffic.player = car
	traffic.focus = car
	crowd.car = car
	crowd.hero = hero
	crowd.traffic = traffic
	crowd.focus = car
	crowd.others = func() -> Array: return police.units + net.near_cars()
	net.name = "Net"
	net.main = self
	add_child(net)
	crowd.knocked_by.connect(net.tell_knocked)
	police.more_people = net.bystanders
	police.more_cars = net.near_cars
	$HUD/Minimap.net = net
	net.changed.connect(_list_friends)
	police.car = car
	police.hero = hero
	police.traffic = traffic
	police.crowd = crowd
	crowd.knocked.connect(_on_knocked)
	police.busted.connect(_on_busted)
	police.message.connect(show_message)
	police.ticket.connect(func(text: String, amount: int) -> void:
		show_message("%s   Fine $%d" % [text, career.lose(amount)], 4.0))
	world.south.focus = car
	signals = Signals.new()
	add_child(signals)
	signals.setup(traffic.junction)
	traffic.signals = signals
	var names := StreetSigns.new()
	names.focus = func() -> Vector3: return player().global_position
	add_child(names)
	world.night_changed.connect(_on_night)
	_on_night(world.night)
	camera.hero = hero
	car.contact_monitor = true
	car.max_contacts_reported = 4
	car.body_entered.connect(_on_crash)
	var mods := Node.new()
	mods.set_script(MODS)
	mods.name = "Mods"
	add_child(mods)
	damage.name = "Damage"
	car.add_child(damage)
	damage.hurt.connect(func(_n: float) -> void:
		hud.hurt()
		hud.spoil_drift())
	damage.wrecked.connect(_on_wrecked)
	go_to(0)
	nav.main = self
	nav.speak = playing
	add_child(nav)
	$HUD/Minimap.nav = nav
	var panel := NavPanel.new()
	panel.nav = nav
	$HUD.add_child(panel)
	big_map.main = self
	big_map.nav = nav
	$HUD.add_child(big_map)
	add_child(career)
	jobs.main = self
	jobs.career = career
	add_child(jobs)
	for n: Control in [$HUD/Speed, $HUD/Unit, $HUD/Gear]:
		n.self_modulate.a = 0.0
	hud.main = self
	hud.career = career
	hud.jobs = jobs
	$HUD.add_child(hud)
	$HUD.move_child(hud, 0)
	$HUD/Minimap.jobs = jobs
	phone.main = self
	phone.career = career
	phone.jobs = jobs
	phone.process_mode = Node.PROCESS_MODE_ALWAYS
	big_map.process_mode = Node.PROCESS_MODE_ALWAYS
	$HUD.add_child(phone)
	add_child(radio)
	photo.main = self
	add_child(photo)
	menu = GameMenu.new()
	menu.main = self
	menu.net = net
	$HUD.add_child(menu)
	var keys := ScreenKeys.new()
	keys.main = self
	add_child(keys)
	Look.dress(self)
	if playing:
		get_tree().auto_accept_quit = false
		_start()
	else:
		damage.process_mode = Node.PROCESS_MODE_DISABLED


## Separate volumes for the radio and for everything else.
func _make_buses() -> void:
	for n in ["Music", "Sounds"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	get_tree().node_added.connect(_on_bus)
	for c in find_children("*", "", true, false):
		_on_bus(c)


func _on_bus(n: Node) -> void:
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D) and n.bus == &"Master":
		n.bus = &"Sounds"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and playing:
		_remember_place()
		career.save()
		get_tree().quit()


# ---------------------------------------------------------------- career and free drive

func start_career(fresh: bool) -> void:
	_leave_title()
	career.start(fresh)
	use_car(career.data.car)
	damage.set_health(float(career.mine().get("health", 100.0)))
	police.tickets = true
	var p: Array = career.data.place
	if p.size() == 3 and p.all(func(v: Variant) -> bool: return v is float and is_finite(v)) and p[0] > -1500 and p[0] < 5500 and p[2] > -1250 and p[2] < 12500:
		start_at(Vector3(p[0], p[1], p[2]))
	else:
		world.set_hour(9.0)
		go_to(3)
	$HUD/Help.visible = false
	_help_left = INF
	jobs.refresh()


func start_free() -> void:
	_leave_title()
	career.save()
	police.tickets = false
	career.on = false
	career.data = Career.FRESH.duplicate(true)
	use_car("swan")
	damage.repair()
	jobs.refresh()
	$HUD/Help.visible = true
	_help_left = 25.0


func _leave_title() -> void:
	camera.title = false
	$HUD/Minimap.visible = true
	hud.visible = true
	for n in ["Place", "Clock"]:
		$HUD.get_node(n).visible = true
	radio.tune(radio.on)


func to_title() -> void:
	if jobs.job:
		jobs.quit_job()
	_remember_place()
	career.save()
	career.on = false
	police.clear()
	hold(false)
	menu.started = false
	show_title()


## The city behind the title screen: a slow pass over the river at golden hour.
func show_title() -> void:
	if on_foot:
		enter_car(true)
	go_to(3)
	world.set_weather(0, true)
	world.set_hour(17.3)
	camera.title = true
	world.south.load_now(Vector3(400, 0, 1400), 800.0)
	$HUD/Help.visible = false
	$HUD/Minimap.visible = false
	hud.visible = false
	for n in ["Place", "Clock"]:
		$HUD.get_node(n).visible = false
	radio.tune(1)


func _remember_place() -> void:
	if not career.on:
		return
	var p := player().global_position
	if p.y > -1.0:
		career.data.place = [p.x, p.y, p.z]
	career.mine().health = damage.health


## Stands still while a menu is open. Friends' games cannot wait, so not when online.
func hold(on: bool) -> void:
	if playing:
		get_tree().paused = on and not net.online


func use_car(id: String) -> void:
	if career.on:
		if career.data.cars.has(car.kind) and career.data.car == car.kind:
			career.mine().health = damage.health
		career.data.car = id
		var c := career.mine()
		GarageCars.dress(car, id, int(c.get("paint", 1)), c)
		damage.repair()
		damage.set_health(float(c.get("health", 100.0)))
		career.touch()
	else:
		GarageCars.dress(car, id, GarageCars.ORDER.find(id) if id != "swan" else 0, {})
		damage.repair()
	car.set_lights(world.night)
	net.tell_ride()


func repaint(i: int) -> void:
	if career.on:
		career.mine().paint = i
		career.touch()
	GarageCars.dress(car, car.kind, i, career.mine() if career.on else {})
	net.tell_ride()


## Races run on empty streets with no police about.
func closed_roads(on: bool) -> void:
	if on == _closed:
		return
	_closed = on
	police.clear()
	police.enabled = not on
	if on:
		_traffic_was = traffic_wanted
		traffic_wanted = false
	else:
		traffic_wanted = _traffic_was
	apply_traffic()


func _on_wrecked() -> void:
	if jobs.stage == "race":
		damage.set_health(25.0)
		return
	if jobs.job:
		jobs.quit_job("WRECKED")
	pause_controls(true)
	await get_tree().create_timer(2.2).timeout
	if _busted or damage.health > 0.0:
		pause_controls(menu.visible)
		return
	var cost := career.lose(150)
	show_message("Towed and patched up" + (": $%d" % cost if cost else ""), 4.0)
	police.clear()
	damage.set_health(45.0)
	reset_to_road()
	pause_controls(menu.visible)


const LESSONS := ["", "Press %s to see the jobs near you", "Pick any job, then follow the blue line to the light", "Press %s for the garage: repairs, paint, upgrades and new cars", "%s opens the map.   Space drifts.   %s changes the radio.   H shows every key"]


## Tips for a new career, one at a time.
func _teach(delta: float) -> void:
	hud.lesson = ""
	if not career.on or career.data.lesson >= 5 or jobs.job:
		if career.on and career.data.lesson == 2 and jobs.job:
			career.data.lesson = 3
		return
	var n: int = career.data.lesson
	_lesson_time += delta
	var done := false
	match n:
		0:
			hud.lesson = "%s and %s to go and brake,  %s and %s to steer" % [Keys.key_name("accelerate"), Keys.key_name("reverse"), Keys.key_name("steer_left"), Keys.key_name("steer_right")]
			done = career.data.metres > 120.0
		1:
			hud.lesson = LESSONS[1] % Keys.key_name("jobs")
			done = phone.visible and phone.tab == 0
		2:
			hud.lesson = LESSONS[2]
		3:
			hud.lesson = LESSONS[3] % Keys.key_name("garage")
			done = phone.visible and phone.tab == 1
		4:
			hud.lesson = LESSONS[4] % [Keys.key_name("open_map"), Keys.key_name("radio")]
			done = _lesson_time > 12.0
	if done:
		_lesson_time = 0.0
		career.data.lesson = n + 1
		career.touch()


## Opens the menu, or goes straight in with -- --host or --join=ADDRESS (and --name=NAME).
func _start() -> void:
	var straight := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			net.my_name = a.trim_prefix("--name=")
		elif a == "--host":
			straight = net.host()
		elif a.begins_with("--port="):
			net.port = clampi(int(a.trim_prefix("--port=")), 1024, 65535)
		elif a.begins_with("--join="):
			straight = net.join(a.trim_prefix("--join="))
	if straight:
		start_free()
		menu.started = true
	else:
		show_title()
		menu.open()


func pause_controls(on: bool) -> void:
	car.player_controlled = not on and not on_foot and not _busted
	if on:
		car.throttle = 0.0
		car.steer = 0.0
		car.handbrake = false
		hero.goal = Vector3.ZERO


func apply_traffic() -> void:
	var on := traffic_wanted and net.leads
	if on != traffic.enabled:
		traffic.set_enabled(on)
	if on != crowd.enabled:
		crowd.set_enabled(on)


func _list_friends() -> void:
	$HUD/Friends.text = "\n".join(net.friends.values().map(func(f: Dictionary) -> String: return f.name)) if net.online else ""


## Next to a friend, a little way back along the road.
func go_near(p: Vector3) -> void:
	if on_foot:
		enter_car(true)
	world.south.load_now(p)
	var r := MapData.nearest_road(p, 2)
	var d: Vector3 = r.direction if r else Vector3.BACK
	var from: Vector3 = r.point if r else p
	# The first free spot behind them, in case several friends arrive at once.
	var slot := 1 + multiplayer.get_unique_id() % 3 if net.online else 1
	for i in 6:
		var at := from - d * 11.0 * (slot + i)
		var face := d
		var back := MapData.nearest_road(at, 1)
		if back and back.distance < 12.0:
			at = back.point
			face = back.direction if back.direction.dot(d) > 0.0 else -back.direction
		at += Vector3(face.z, 0, -face.x) * 1.5
		if i == 5 or net.near_cars().all(func(c: RemoteCar) -> bool: return c.global_position.distance_to(at) > 7.0):
			car.place(MapData.facing(at, face))
			break
	police.clear()
	camera.snap()


func _on_night(on: bool) -> void:
	car.set_lights(on)
	traffic.set_night(on)


func _show_hero(on: bool) -> void:
	hero.visible = on
	hero.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	hero.collision_layer = 8 if on else 0


func show_message(text: String, seconds := 3.0) -> void:
	$HUD/Message.text = text
	_msg_time = seconds


func player() -> Node3D:
	return hero if on_foot else car


func go_to(i: int) -> void:
	if on_foot:
		enter_car(true)
	place = i % MapData.spawns.size()
	var t := MapData.spawn_transform(place)
	world.south.load_now(t.origin)
	car.place(t)
	if net.leads:
		traffic.refill()
		crowd.refill()
	police.clear()
	camera.snap()
	$HUD/Place.text = MapData.spawns[place].name
	_street_timer = 2.0


## Puts the player on the road nearest to p, anywhere on the map.
func start_at(p: Vector3) -> void:
	if on_foot:
		enter_car(true)
	world.south.load_now(p)
	car.place(Transform3D(Basis(), p + Vector3.UP * 0.3))
	reset_to_road()
	if net.leads:
		traffic.refill()
		crowd.refill()
		traffic.clear_around(car.global_position, 14.0)
	police.clear()
	camera.snap()
	_street_timer = 0.0
	if nav.active:
		nav.go(nav.goal, nav.goal_name)


func reset_to_road() -> void:
	var near := MapData.nearest_road(car.global_position)
	if near.is_empty():
		go_to(place)
		return
	var best := Transform3D()
	for off: float in [0.0, 9.0, -9.0, 18.0, -18.0, 30.0, -30.0, 45.0, -45.0]:
		var r := near if off == 0.0 else MapData.nearest_road(near.point + near.direction * off)
		if r.is_empty():
			continue
		var d: Vector3 = r.direction
		if d.dot(car.global_basis.z) < 0.0 and not r.oneway:
			d = -d
		var t := _in_lane(r, d)
		if off == 0.0:
			best = t
		if _room_ahead(t):
			best = t
			break
		if not r.oneway and _room_ahead(_in_lane(r, -d)):
			best = _in_lane(r, -d)
			break
	car.place(best)
	traffic.clear_around(best.origin, 14.0)
	camera.snap()


func _in_lane(r: Dictionary, d: Vector3) -> Transform3D:
	var p: Vector3 = r.point
	if not r.oneway:
		p += Vector3.UP.cross(d).normalized() * r.width * 0.25  # keep left
	return MapData.facing(p, d)


## Nothing solid where the car would stand, nor for the next 9 m.
func _room_ahead(t: Transform3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(2.0, 0.9, 13.5)
	q.shape = b
	q.transform = t * Transform3D(Basis(), Vector3(0, 1.1, 4.5))
	q.collision_mask = 2
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------------------------------------------------------------- on foot

func leave_car() -> bool:
	if on_foot or car.linear_velocity.length() > 3.0:
		return false
	for side in [-1.0, 1.0, 0.0]:  # the driver sits on the right, as in all of Australia
		var out: Vector3 = car.global_basis.x * 1.5 * side if side else -car.global_basis.z * 3.0
		var p: Vector3 = car.global_position + out
		var space := get_world_3d().direct_space_state
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 0.9, p + Vector3.UP * 0.9, 3)):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p - Vector3.UP * 2.0, 1))
		if hit:
			on_foot = true
			car.player_controlled = false
			car.throttle = 0.0
			car.steer = 0.0
			car.handbrake = true
			_show_hero(true)
			hero.place(hit.position + Vector3.UP * 0.05, car.global_basis.z)
			_switch(hero)
			return true
	return false


func enter_car(anywhere := false) -> bool:
	if not on_foot or not anywhere and hero.global_position.distance_to(car.global_position) > 3.6:
		return false
	on_foot = false
	police.surrendering = false
	hero.person.action = ""
	_show_hero(false)
	car.player_controlled = true
	car.handbrake = false
	_switch(car)
	return true


func _switch(to: Node3D) -> void:
	police.on_foot = on_foot
	camera.on_foot = on_foot
	$HUD/Minimap.target = to
	traffic.focus = to
	crowd.focus = to
	world.south.focus = to
	hud.spoil_drift()
	$HUD/Speed.visible = not on_foot
	$HUD/Unit.visible = not on_foot
	$HUD/Gear.visible = not on_foot
	camera.snap()


func _walk() -> void:
	var v := Vector2(Input.get_axis("steer_left", "steer_right"), Input.get_axis("reverse", "accelerate")).limit_length()
	var d := Vector3(sin(camera.yaw), 0, cos(camera.yaw))
	var dir := d * v.y + Vector3(-d.z, 0, d.x) * v.x
	police.surrendering = Input.is_action_pressed("surrender")
	if police.surrendering:
		hero.goal = Vector3.ZERO
		hero.person.action = "hands_up"
		return
	if hero.person.action == "hands_up":
		hero.person.action = ""
	hero.goal = dir * (6.2 if Input.is_action_pressed("sprint") else 2.0)
	if Input.is_action_just_pressed("jump") and hero.is_on_floor():
		hero.velocity.y = 5.2


# ---------------------------------------------------------------- consequences

func _on_knocked(_p: Object, kmh: float) -> void:
	hit_person(kmh)


func hit_person(kmh: float) -> void:
	$Thump.play()
	police.crime("Hit and run" if kmh > 35.0 else "Pedestrian knocked over", 2.0 if kmh > 60.0 else 1.25 if kmh > 30.0 else 0.8, car.global_position)


func _on_crash(body: Node) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _last_hit < 1.2:
		return
	# Only what you did counts: not a nudge in a queue, and not somebody running into you.
	var mine := _speed_was
	var theirs: Vector3 = body.velocity() if body is TrafficCar else body.linear_velocity if body is RigidBody3D else Vector3.ZERO
	var toward: Vector3 = (body.global_position - car.global_position).normalized() if body is Node3D else Vector3.ZERO
	var blame := mine.dot(toward)
	if blame < 5.5 or (mine - theirs).dot(toward) < 5.0:
		return
	if body is PoliceCar and car.linear_velocity.length() > 4.0:
		_last_hit = now
		police.crime("Rammed a police car", 1.0, car.global_position)
		crowd.alarm(car.global_position, 28.0)
		net.ask("alarm", car.global_position, Vector3.ZERO)
	elif body is RemoteCar and body.peer:
		pass  # bumping a friend is between the two of you
	elif body is TrafficCar and not body.was_loose:
		_last_hit = now
		body.was_loose = true
		crowd.alarm(car.global_position, 28.0)
		police.crime("Dangerous driving", 1.0 if body.patrol else 0.5, car.global_position)


func _on_busted() -> void:
	if _busted:
		return
	_busted = true
	var fine: int = maxi(police.fine(), 150)
	if career.on:
		career.data.busted += 1
		fine = career.lose(fine)
	if jobs.job and jobs.job.kind != "race":
		jobs.quit_job("ARRESTED")
	hero.person.action = "cuffed"
	hero.goal = Vector3.ZERO
	car.player_controlled = false
	car.throttle = 0.0
	car.handbrake = true
	$HUD/Busted.visible = true
	$HUD/Busted/Text.text = "BUSTED\nFined $%d" % fine
	$HUD/Busted.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property($HUD/Busted, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.2)
	tw.tween_callback(func() -> void:
		var best := 0
		for i in MapData.spawns.size():
			if MapData.spawn_transform(i).origin.distance_to(player().global_position) < MapData.spawn_transform(best).origin.distance_to(player().global_position):
				best = i
		on_foot = true
		enter_car(true)
		go_to(best))
	tw.tween_property($HUD/Busted, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func() -> void:
		$HUD/Busted.visible = false
		_busted = false)


func _unhandled_input(e: InputEvent) -> void:
	if menu and menu.visible or big_map.visible or phone.visible or photo.on:
		return
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("pause"):
		menu.open()
	elif _busted:
		return
	elif e.is_action_pressed("radio"):
		show_message(radio.tune(radio.on + 1), 1.8)
	elif jobs.stage in ["line_up", "count"]:
		return
	elif e.is_action_pressed("open_map"):
		big_map.open()
	elif e.is_action_pressed("jobs"):
		phone.open(0)
	elif e.is_action_pressed("garage"):
		phone.open(1)
	elif e.is_action_pressed("photo_mode"):
		photo.open()
	elif e.is_action_pressed("enter_exit"):
		if on_foot:
			if not enter_car():
				show_message("Walk back to your car to get in", 1.5)
		elif not leave_car():
			show_message("Stop the car first", 1.5)
	elif e.is_action_pressed("interact") and on_foot:
		if crowd.greet(hero.global_position):
			hero.person.say("Hey, how's it going?", 1.6)
		elif not net.leads:
			net.ask("greet", hero.global_position, Vector3.ZERO)
	elif e.is_action_pressed("horn") and not on_foot:
		crowd.horn(car.global_position, car.global_basis.z)
		net.ask("horn", car.global_position, car.global_basis.z)
	elif e.is_action_pressed("reset_car") and jobs.stage == "race":
		jobs.back_on_course()
	elif e.is_action_pressed("reset_car") and not on_foot:
		if police.stars == 0:
			reset_to_road()
		else:
			car.place(MapData.facing(car.global_position + Vector3.UP * 0.5, Vector3(car.global_basis.z.x, 0, car.global_basis.z.z).normalized()))
	elif e.is_action_pressed("next_place") and jobs.job:
		show_message("Not during a job", 1.5)
	elif e.is_action_pressed("next_place"):
		go_to(place + 1)
	elif e.is_action_pressed("go_to_friend"):
		if net.friend_positions():
			go_near(net.friend_positions()[0])
	elif (e.is_action_pressed("toggle_night") or e.is_action_pressed("change_weather")) and net.online and not multiplayer.is_server():
		show_message("The host sets the time and weather", 2.0)
	elif e.is_action_pressed("toggle_night"):
		world.set_night(not world.night)
	elif e.is_action_pressed("change_weather"):
		world.set_weather((world.weather + 1) % 3)
		show_message(["Clearing up", "Clouds rolling in", "Rain on the way"][world.weather], 2.0)
	elif e.is_action_pressed("toggle_traffic") and _closed:
		pass
	elif e.is_action_pressed("toggle_traffic"):
		traffic_wanted = not traffic_wanted
		apply_traffic()
	elif e.is_action_pressed("mark_place"):
		var ahead: Vector3 = player().global_position + player().global_basis.z * 15.0
		show_message("Spot marked for your next Blender import" if MODS.mark(ahead) else "Could not save the spot")
	elif e.is_action_pressed("mute"):
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	elif e.is_action_pressed("toggle_help"):
		$HUD/Help.visible = not $HUD/Help.visible
		_help_left = INF


func _physics_process(_delta: float) -> void:
	car.road = 1.0 - 0.25 * world.wet
	crowd.people_count = 46 if world.rain < 0.3 else 22
	if not on_foot and car.linear_velocity.length() > 4.0 and car.global_position.distance_to(_car_was) < 5.0 and signals.ran_red(_car_was, car.global_position):
		police.ran_red(car.global_position)
	_car_was = car.global_position
	_speed_was = car.linear_velocity
	traffic.others = police.units + net.near_cars()
	traffic.people = crowd.on_road() + net.walkers()
	if on_foot:
		traffic.people.append(hero.global_position)
		if not _busted and not menu.visible and not big_map.visible:
			_walk()
	for u in police.units:
		if u.officer:
			traffic.people.append(u.officer.global_position)
	# In the river, or under the map.
	if car.global_position.y < -1.2 and jobs.stage == "race":
		jobs.back_on_course()
	elif car.global_position.y < -1.2:
		reset_to_road()
	if on_foot and hero.global_position.y < -1.3:
		enter_car(true)
		reset_to_road()


func _process(delta: float) -> void:
	if playing:
		_teach(delta)
		damage.process_mode = Node.PROCESS_MODE_INHERIT if menu.damage else Node.PROCESS_MODE_DISABLED
		radio.volume_db = -60.0 if on_foot else 0.0
		if career.on:
			career.data.seconds += delta
			if not on_foot:
				career.data.metres += absf(car.speed()) * delta
			_last_place += delta
			if _last_place > 10.0:
				_last_place = 0.0
				_remember_place()
				career.touch()
	$HUD/Speed.text = "%d" % roundi(absf(car.speed()) * 3.6)
	$HUD/Gear.text = "R" if car.speed() < -0.8 else "Gear %d" % $Car/Sound.gear()
	_msg_time -= delta
	if _help_left < INF and not menu.visible:
		_help_left -= delta
		if _help_left < 0.0:
			_help_left = INF
			$HUD/Help.visible = false
	$HUD/Message.visible = _msg_time > 0.0
	var s := police.stars
	$HUD/Stars.visible = s > 0
	if s > 0:
		$HUD/Stars.text = "★".repeat(s) + "☆".repeat(Police.MAX_STARS - s)
		$HUD/Stars.modulate.a = 1.0 if police.seen or fposmod(Time.get_ticks_msec() * 0.002, 1.0) < 0.6 else 0.25
		$HUD/Hint.text = "ARREST %d%%" % (police.arrest * 100) if police.arrest > 0.05 else "Police can see you" if police.seen else "Stay hidden: %d" % ceili(police.seconds_to_escape() - police.lost)
	$HUD/Hint.visible = s > 0 or on_foot
	if s == 0 and on_foot:
		$HUD/Hint.text = "%s: get in" % Keys.key_name("enter_exit") if hero.global_position.distance_to(car.global_position) < 3.6 else ""
	$HUD/Clock.text = "%s  %s" % [world.clock(), world.WEATHER[world.weather]]
	_street_timer -= delta
	if _street_timer <= 0.0:
		_street_timer = 0.3
		var at := player().global_position
		var r := MapData.nearest_road(at, 1, true)
		$HUD/Place.text = (r.name + ", " if r and r.distance < 30.0 else "") + MapData.suburb(at)
