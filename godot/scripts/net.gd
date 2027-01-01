class_name Net
extends Node
## Play with friends. One player hosts, or somebody runs the game as a server (-- --server); the others join with a
## short code or an address (UDP port 24560).
## Everyone runs their own car, walker and police. Players close to each other share one set of traffic and
## pedestrians, run by whichever of them has the lowest number (the host, if they are there).

signal status(text: String)
signal changed

const PORT := 24560
const MAX_PLAYERS := 8
const TRIES := 4
const VERSION := "perth-6"
const CODE := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const TOGETHER := 300.0       # closer than this, players share traffic
const APART := 400.0
const ACTIONS := ["", "talk", "hands_up", "film", "cower", "down", "cuffed", "aim", "point", "wave"]
const COLOURS := [Color(0.55, 0.02, 0.02), Color(0.03, 0.16, 0.55), Color(0.75, 0.45, 0.02), Color(0.04, 0.35, 0.12), Color(0.6, 0.6, 0.62), Color(0.3, 0.05, 0.4), Color(0.02, 0.35, 0.4), Color(0.06, 0.06, 0.07)]
const CAR_SIZE := 12
const PED_SIZE := 11

var main: Node3D
var my_name := "Player"
var online := false
var friends: Dictionary = {}      # peer -> {name, car, walker, puppet, on_foot, speed}
var leads := true                 # this computer runs the traffic here
var leader := 1
var router_open := false
var port := PORT
var code := ""                    # what friends type to join
var stats := {sent = 0, got = 0}

var _cars: Dictionary = {}        # [peer, number] -> RemoteCar: shared traffic and friends' police
var _people: Dictionary = {}      # [peer, number] -> {who, puppet, speed}
var _names: Dictionary = {}
var _links: Dictionary = {}
var _tick := 0
var _find_host := false
var _joining := ""
var _attempt := 1
var _upnp: UPNP
var _thread: Thread


func _ready() -> void:
	status.connect(func(t: String) -> void: print("NET ", t.replace("\n", "  ")))
	multiplayer.peer_disconnected.connect(_gone)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, my_name, VERSION))
	multiplayer.connection_failed.connect(_no_answer)
	multiplayer.server_disconnected.connect(func() -> void: leave("The host left. You are playing alone now."))


func host(most := MAX_PLAYERS - 1) -> bool:
	leave("")
	var p := ENetMultiplayerPeer.new()
	if p.create_server(port, most) != OK:
		status.emit("Could not host: port %d is already in use on this computer" % port)
		return false
	multiplayer.multiplayer_peer = p
	online = true
	_names = {1: my_name}
	var home := Array(addresses()).filter(func(a: String) -> bool: return not a.begins_with("100."))
	var private := Array(addresses()).filter(func(a: String) -> bool: return a.begins_with("100."))
	code = code_for(home[0], port) if home else ""
	status.emit("Hosting. Friends on your Wi-Fi can join with the code %s%s" % [code if code else str(port), "\nFriends on your private network app: " + ", ".join(private.map(func(a: String) -> String: return code_for(a, port))) if private else ""])
	changed.emit()
	return true


## Tries a few times by itself: the first packets are often lost while a router, firewall or permission question wakes up.
func join(address: String, attempt := 1) -> bool:
	leave("")
	var at := read_address(address)
	var p := ENetMultiplayerPeer.new()
	if at.is_empty() or p.create_client(at[0], at[1]) != OK:
		status.emit("That code or address does not look right")
		return false
	multiplayer.multiplayer_peer = p
	_joining = address
	_attempt = attempt
	status.emit("Connecting..." if attempt == 1 else "Still trying (%d of %d)..." % [attempt, TRIES])
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer == p and not online:
			_no_answer())
	return true


func _no_answer() -> void:
	if _joining and _attempt < TRIES:
		join(_joining, _attempt + 1)
	else:
		leave("No answer. Check the code, and that the host's game is still open and their router lets friends in.")


func leave(why: String) -> void:
	_joining = ""
	for id in friends.keys():
		_drop_friend(id)
	for d in [_cars, _people]:
		for k in d.keys():
			_free(d, k)
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	code = ""
	_links.clear()
	_lead(true)
	if why:
		status.emit(why)
	changed.emit()


## This computer's addresses on the local network.
func addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)) or (a.begins_with("100.") and int(a.get_slice(".", 1)) in range(64, 128)):
			out.append(a)
	return out


## An address and port as ten letters and digits, with two bits to catch typing mistakes.
static func code_for(address: String, on_port: int) -> String:
	var b := address.split(".")
	if b.size() != 4:
		return ""
	var n := 0
	for x in b:
		n = n * 256 + int(x)
	n = n * 65536 + on_port
	n = n * 4 + _check(n)
	var out := ""
	for i in 10:
		out = CODE[n & 31] + out
		n >>= 5
	return out.left(5) + "-" + out.right(5)


static func _check(n: int) -> int:
	var c := 1
	while n:
		c = (c * 7 + (n & 31)) % 1021
		n >>= 5
	return c & 3


## Takes a join code, an address, or address:port. Returns [address, port], or nothing if it makes no sense.
static func read_address(text: String) -> Array:
	var t := text.strip_edges()
	var c := t.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if not "." in t and not ":" in t and c.length() == 10:
		var n := 0
		for ch in c:
			if CODE.find(ch) < 0:
				return []
			n = n * 32 + CODE.find(ch)
		if _check(n >> 2) != n & 3:
			return []
		n >>= 2
		var a := n >> 16
		return ["%d.%d.%d.%d" % [a >> 24 & 255, a >> 16 & 255, a >> 8 & 255, a & 255], n & 65535]
	if t.count(":") == 1:
		var p := t.get_slice(":", 1)
		return [t.get_slice(":", 0), int(p)] if p.is_valid_int() and int(p) > 0 and int(p) < 65536 and t.get_slice(":", 0) else []
	return [t, PORT] if t and not " " in t else []


## Addresses that only work inside a home or a provider's own network.
static func private_address(a: String) -> bool:
	var p := a.split(".")
	return p.size() != 4 or p[0] in ["10", "127", "0"] or a.begins_with("192.168.") or (p[0] == "172" and int(p[1]) in range(16, 32)) or (p[0] == "100" and int(p[1]) in range(64, 128))


## Only when the player presses the button: asks the home router to pass the game's port to this computer.
func open_router() -> void:
	if _thread:
		return
	status.emit("Asking your router...")
	_thread = Thread.new()
	_thread.start(func() -> void:
		var u := UPNP.new()
		var said := "Your router did not answer. Forward UDP port %d to this computer, or use a private network app such as Tailscale." % port
		var ok := false
		if u.discover(2500) == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
			ok = u.add_port_mapping(port, port, "Perth Drive", "UDP", 21600) == UPNP.UPNP_RESULT_SUCCESS
			var outside := u.query_external_address() if ok else ""
			if not ok:
				said = "Your router refused. Forward UDP port %d to this computer yourself." % port
			elif private_address(outside):
				said = "Your internet provider shares one address between several homes, so friends cannot reach you directly. Use a private network app such as Tailscale, or run the server somewhere else."
			else:
				code = code_for(outside, port)
				said = "Friends anywhere can join with the code %s (open until you quit)" % code
		_router_done.call_deferred(u, ok, said))


func _router_done(u: UPNP, ok: bool, said: String) -> void:
	_thread.wait_to_finish()
	_thread = null
	router_open = ok
	_upnp = u if ok else null
	status.emit(said)
	changed.emit()


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
	if _upnp:
		_upnp.delete_port_mapping(port, "UDP")
	if online:
		multiplayer.multiplayer_peer.close()


# ---------------------------------------------------------------- coming and going

@rpc("any_peer", "reliable")
func _hello(called: String, version: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_refused.rpc_id(id, "You and the host have different versions of the game")
		return
	_names[id] = called.strip_edges().left(16) if called.strip_edges() else "Player %d" % _names.size()
	_welcome.rpc(_names)
	_send_world()
	_know(_names)


@rpc("authority", "reliable")
func _refused(why: String) -> void:
	leave(why.left(120))


@rpc("authority", "reliable")
func _welcome(names: Dictionary) -> void:
	if not online:
		online = true
		_find_host = true
		status.emit("You are in")
	_know(names)


func _know(names: Dictionary) -> void:
	var order := names.keys()
	order.sort()
	for id in order:
		if not id is int or id == multiplayer.get_unique_id() or friends.has(id) or friends.size() >= MAX_PLAYERS:
			continue
		var c := RemoteCar.new()
		c.peer = id
		c.build(RemoteCar.SPORT, COLOURS[order.find(id) % COLOURS.size()])
		main.add_child(c)
		c.engine_sound()
		c.global_position = Vector3(0, -50, 0)
		_tag(c, str(names[id]).left(16), 2.1)
		var w := Person.new()
		var r := RandomNumberGenerator.new()
		r.seed = id
		w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		main.add_child(w)
		w.setup(r)
		w.visible = false
		_tag(w, str(names[id]).left(16), 2.25)
		friends[id] = {name = str(names[id]).left(16), car = c, walker = w, puppet = RemoteCar.Puppet.new(), on_foot = false, speed = 0.0, heard = false}
		main.show_message("%s joined.   Press %s to race each other" % [friends[id].name, Keys.key_name("jobs")], 5.0)
		_ride.rpc_id(id, GarageCars.CARS[main.car.kind].body, main.car.paint_colour)
		print("NET ", friends[id].name, " is here")
	changed.emit()


## Tells friends which car you are in, and its colour.
func tell_ride() -> void:
	if online and friends:
		_ride.rpc(GarageCars.CARS[main.car.kind].body, main.car.paint_colour)


@rpc("any_peer", "reliable")
func _ride(body: int, colour: Color) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not friends.has(id) or body < 0 or body >= RemoteCar.BODIES.size():
		return
	var old: RemoteCar = friends[id].car
	var c := RemoteCar.new()
	c.peer = id
	c.build(body, colour.clamp())
	main.add_child(c)
	c.engine_sound()
	c.net = old.net
	c.global_transform = old.global_transform
	_tag(c, friends[id].name, 2.1)
	friends[id].car = c
	_group()
	old.queue_free()


## Any player can start a race for everyone.
func start_race(i: int) -> void:
	if main.jobs.stage in ["line_up", "count", "race"]:
		return
	_race.rpc(i)
	_enter_race(i)


@rpc("any_peer", "reliable")
func _race(i: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if friends.has(id) and i >= 0 and i < Jobs.RACES.size() and not main.jobs.stage in ["line_up", "count", "race"]:
		_enter_race(i)
		main.show_message("%s started a race" % friends[id].name)


func _enter_race(i: int) -> void:
	var all := friends.keys() + [multiplayer.get_unique_id()]
	all.sort()
	for s: Control in [main.phone, main.big_map, main.menu]:
		if s.visible:
			s.close()
	main.jobs.join_race(i, all.find(multiplayer.get_unique_id()))


func race_done(seconds: float) -> void:
	_raced.rpc(seconds)


@rpc("any_peer", "reliable")
func _raced(seconds: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if friends.has(id) and is_finite(seconds):
		main.hud.pop("%s finished in %s" % [friends[id].name, Jobs.clock_text(clampf(seconds, 0.0, 5999.0))], Look.SKY)


func _tag(n: Node3D, text: String, y: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 30
	l.outline_size = 10
	l.position.y = y
	l.modulate = Color(0.6, 1.0, 0.7)
	l.visibility_range_end = 900.0
	n.add_child(l)


func _gone(id: int) -> void:
	_names.erase(id)
	if friends.has(id):
		main.show_message("%s left" % friends[id].name)
		_drop_friend(id)
	changed.emit()


func _drop_friend(id: int) -> void:
	friends[id].car.queue_free()
	friends[id].walker.queue_free()
	friends.erase(id)
	for d in [_cars, _people]:
		for k in d.keys():
			if k[0] == id:
				_free(d, k)


func _free(d: Dictionary, k: Array) -> void:
	(d[k] if d == _cars else d[k].who).queue_free()
	d.erase(k)


func friend_position(id: int) -> Vector3:
	return friends[id].walker.global_position if friends[id].on_foot else friends[id].car.global_position


## For the map and the traffic.
func friend_positions() -> Array:
	return friends.keys().filter(func(i: int) -> bool: return friends[i].heard).map(friend_position)


func near_cars() -> Array:
	return friends.values().filter(func(f: Dictionary) -> bool: return f.heard).map(func(f: Dictionary) -> RemoteCar: return f.car) + _cars.values()


func walkers() -> Array:
	return friends.values().filter(func(f: Dictionary) -> bool: return f.on_foot).map(func(f: Dictionary) -> Vector3: return f.walker.global_position)


func bystanders() -> Array:
	return _people.values().map(func(p: Dictionary) -> Vector3: return p.who.global_position)


# ---------------------------------------------------------------- sending

func _physics_process(_delta: float) -> void:
	if not online:
		return
	_tick += 1
	if _tick % 3 == 0:
		_send_me()
	if _tick % 30 == 0:
		_group()
	if _tick % 6 == 0 and friends:
		_send_street()
	if _tick % 120 == 0 and multiplayer.is_server():
		_send_world()


func _process(delta: float) -> void:
	for f in friends.values():
		if f.on_foot:
			f.puppet.follow(f.walker, delta)
			f.walker.animate(delta, f.speed)
	for k in _people.keys():
		var p: Dictionary = _people[k]
		p.puppet.follow(p.who, delta)
		if p.puppet.age > 1.5:
			_free(_people, k)
		else:
			p.who.animate(delta, p.speed)
	for k in _cars.keys():
		if _cars[k].net.age > 1.5:
			_free(_cars, k)


func _put(a: PackedFloat32Array, p: Vector3, q: Quaternion, v: Vector3) -> void:
	a.append_array(PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z]))


func _send_me() -> void:
	var car: PerthCar = main.car
	var hero: Walker = main.hero
	var a := PackedFloat32Array([int(main.on_foot) + 2 * int(Input.is_action_pressed("horn") and car.player_controlled), car.steering, hero.speed(), maxi(ACTIONS.find(hero.person.action), 0)])
	_put(a, car.global_position, car.global_basis.get_rotation_quaternion(), car.linear_velocity)
	_put(a, hero.global_position, hero.global_basis.get_rotation_quaternion(), hero.velocity)
	_me.rpc(a)


func _fine(a: PackedFloat32Array, size: int, most: int) -> bool:
	if a.size() % size != 0 or a.size() > size * most:
		return false
	for f in a:
		if not is_finite(f) or absf(f) > 1.0e7:
			return false
	return true


@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func _me(a: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not friends.has(id) or a.size() != 24 or not _fine(a, 24, 1):
		return
	stats.got += 1
	var f: Dictionary = friends[id]
	var flags := int(a[0])
	f.on_foot = flags & 1 == 1
	f.speed = a[2]
	f.walker.visible = f.on_foot
	f.walker.action = ACTIONS[clampi(int(a[3]), 0, ACTIONS.size() - 1)]
	f.car.steer = a[1]
	f.car.set_horn(flags & 2 == 2)
	f.car.net.heard(Vector3(a[4], a[5], a[6]), Quaternion(a[7], a[8], a[9], a[10]), Vector3(a[11], a[12], a[13]))
	f.puppet.heard(Vector3(a[14], a[15], a[16]), Quaternion(a[17], a[18], a[19], a[20]), Vector3(a[21], a[22], a[23]))
	f.heard = true
	if _find_host:    # start near the host, or the first player heard on a server
		_find_host = false
		main.go_near(Vector3(a[14], a[15], a[16]) if f.on_foot else Vector3(a[4], a[5], a[6]))


func _send_world() -> void:
	var w: Node3D = main.world
	_world.rpc(PackedFloat32Array([w.hour, w.weather, w.cloud, w.rain, w.wet, main.signals.clock]))


@rpc("authority", "reliable")
func _world(a: PackedFloat32Array) -> void:
	if a.size() != 6 or not _fine(a, 6, 1):
		return
	var w: Node3D = main.world
	if absf(angle_difference(w.hour / 24.0 * TAU, a[0] / 24.0 * TAU)) > 0.01:
		w.set_hour(a[0])
	w.weather = clampi(int(a[1]), 0, 2)
	w.cloud = clampf(a[2], 0.0, 1.0)
	w.rain = clampf(a[3], 0.0, 1.0)
	w.wet = clampf(a[4], 0.0, 1.0)
	w._weather_left = 1000.0
	if absf(main.signals.clock - a[5]) > 0.3:
		main.signals.clock = a[5]


## Players linked by being close to each other (or through somebody in between) share one street.
func _group() -> void:
	var me := multiplayer.get_unique_id()
	var at := {me: main.player().global_position}
	for id in friends:
		if friends[id].heard:
			at[id] = friend_position(id)
	var ids := at.keys()
	for a in ids:
		for b in ids:
			if a < b:
				_links[[a, b]] = at[a].distance_to(at[b]) < (APART if _links.get([a, b], false) else TOGETHER)
	var mine := [me]
	var i := 0
	while i < mine.size():
		for b in ids:
			if not b in mine and _links.get([mini(mine[i], b), maxi(mine[i], b)], false):
				mine.append(b)
		i += 1
	leader = mine.min()
	_lead(leader == me)
	var nodes: Array[Node3D] = [main.player()]
	for b in mine:
		if b != me:
			nodes.append(friends[b].walker if friends[b].on_foot else friends[b].car)
	main.traffic.company = nodes if leads else ([] as Array[Node3D])
	main.crowd.company = main.traffic.company


func _lead(on: bool) -> void:
	if on == leads or main == null:
		return
	leads = on
	main.apply_traffic()
	if on:
		for d in [_cars, _people]:
			for k in d.keys():
				if k[1] >= 0:
					_free(d, k)


func _send_street() -> void:
	var cars: Array = []
	var people: Array = []
	if leads and main.traffic.company.size() > 1:
		for c in main.traffic.cars:
			cars.append([c.get_instance_id() % 1000000, c, c.velocity(), c.look, 1.0 if c.loose else 0.0])
		for p in main.crowd.people:
			people.append([p.number, p.who, p.speed])
	for u in main.police.units:  # negative numbers: this player's police
		cars.append([-(u.get_instance_id() % 1000000) - 1, u, u.linear_velocity, 30, 2.0 if u.chasing else 0.0])
		if u.officer:
			people.append([-(u.officer.get_instance_id() % 1000000) - 1, u.officer.person, u.officer.speed()])
	for id in friends:
		if not friends[id].heard:
			continue
		var at := friend_position(id)
		var a := PackedFloat32Array()
		for c in cars:
			if c[1].global_position.distance_to(at) < 480.0:
				a.append(c[0])
				_put(a, c[1].global_position, c[1].global_basis.get_rotation_quaternion(), c[2])
				a.append(c[3] * 4 + c[4])
			if a.size() >= CAR_SIZE * 24:
				_street_cars.rpc_id(id, a)
				stats.sent += 1
				a = PackedFloat32Array()
		if a:
			_street_cars.rpc_id(id, a)
			stats.sent += 1
		a = PackedFloat32Array()
		for p in people:
			var t: Transform3D = p[1].global_transform
			if t.origin.distance_to(at) < 170.0:
				var q := t.basis.get_rotation_quaternion()
				a.append_array(PackedFloat32Array([p[0], t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w, p[2], maxi(ACTIONS.find(p[1].action), 0), p[1].seed_used]))
			if a.size() >= PED_SIZE * 26:
				_street_people.rpc_id(id, a)
				a = PackedFloat32Array()
		if a:
			_street_people.rpc_id(id, a)


@rpc("any_peer", "unreliable", "call_remote", 2)
func _street_cars(a: PackedFloat32Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not friends.has(from) or not _fine(a, CAR_SIZE, 24):
		return
	for i in range(0, a.size(), CAR_SIZE):
		var n := int(a[i])
		if n >= 0 and (from != leader or leads):
			continue
		var k := [from, n]
		var code := int(a[i + 11])
		if not _cars.has(k):
			if _cars.size() > 160:
				return
			var c := RemoteCar.new()
			c.key = n
			@warning_ignore("integer_division")
			var look := clampi(code / 4, 0, 6 * 10 - 1)
			@warning_ignore("integer_division")
			c.build(look / 10, Color(0.82, 0.83, 0.84) if look / 10 == RemoteCar.POLICE else Traffic.PAINTS[look % 10 % Traffic.PAINTS.size()])
			main.add_child(c)
			c.set_tail(main.traffic.tail_material())
			c.set_head(main.traffic.head_material())
			_cars[k] = c
		_cars[k].net.heard(Vector3(a[i + 1], a[i + 2], a[i + 3]), Quaternion(a[i + 4], a[i + 5], a[i + 6], a[i + 7]), Vector3(a[i + 8], a[i + 9], a[i + 10]))
		_cars[k].was_loose = code % 4 == 1
		if _cars[k].kind == RemoteCar.POLICE:
			_cars[k].set_chasing(code % 4 == 2)


@rpc("any_peer", "unreliable", "call_remote", 2)
func _street_people(a: PackedFloat32Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not friends.has(from) or not _fine(a, PED_SIZE, 26):
		return
	for i in range(0, a.size(), PED_SIZE):
		var n := int(a[i])
		if n >= 0 and (from != leader or leads):
			continue
		var k := [from, n]
		if not _people.has(k):
			if _people.size() > 120:
				return
			var w := Person.new()
			var r := RandomNumberGenerator.new()
			r.seed = int(a[i + 10])
			w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			main.add_child(w)
			w.setup(r, n < 0)
			_people[k] = {who = w, puppet = RemoteCar.Puppet.new(), speed = 0.0}
		var q := Quaternion(a[i + 4], a[i + 5], a[i + 6], a[i + 7])
		var p: Dictionary = _people[k]
		p.speed = clampf(a[i + 8], 0.0, 8.0)
		p.who.action = ACTIONS[clampi(int(a[i + 9]), 0, ACTIONS.size() - 1)]
		p.puppet.heard(Vector3(a[i + 1], a[i + 2], a[i + 3]), q, (q.normalized() * Vector3.BACK) * p.speed if p.who.action != "down" else Vector3.ZERO)


## The player running the street tells whoever's car it was.
func tell_knocked(peer: int, kmh: float) -> void:
	if friends.has(peer):
		_you_hit.rpc_id(peer, kmh)


@rpc("any_peer", "reliable")
func _you_hit(kmh: float) -> void:
	if multiplayer.get_remote_sender_id() == leader and is_finite(kmh):
		main.hit_person(clampf(kmh, 0.0, 400.0))


## Talking to, or honking at, people another computer is running.
func ask(what: String, p: Vector3, d: Vector3) -> void:
	if not leads and friends.has(leader):
		_asked.rpc_id(leader, what, p, d)


@rpc("any_peer", "reliable")
func _asked(what: String, p: Vector3, d: Vector3) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not leads or not friends.has(from) or not p.is_finite() or not d.is_finite():
		return
	if what == "horn":
		main.crowd.horn(p, d.normalized())
	elif what == "alarm":
		main.crowd.alarm(p, 28.0)
	elif what == "greet" and main.crowd.greet(p):
		_says.rpc_id(from, main.crowd.greeted.number, main.crowd.greeted.who.last_said)


@rpc("any_peer", "reliable")
func _says(n: int, text: String) -> void:
	var k := [multiplayer.get_remote_sender_id(), n]
	if _people.has(k):
		_people[k].who.say(text.left(60))
