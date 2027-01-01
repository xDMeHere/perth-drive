class_name Phone
extends ColorRect
## Jobs, garage and progress. Y opens the jobs, V the garage.

var main: Node3D
var career: Career
var jobs: Jobs
var tab := 0
var _page := VBoxContainer.new()
var _tabs: Array[Button] = []
var _head := Label.new()
var _looking := ""           # car shown in the garage


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(0.01, 0.02, 0.035, 0.55)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 740)
	var centre := CenterContainer.new()
	add_child(centre)
	centre.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	for i in 3:
		var b := Button.new()
		b.text = ["Jobs", "Garage", "Progress"][i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(140, 44)
		b.pressed.connect(show_tab.bind(i))
		top.add_child(b)
		_tabs.append(b)
	_head.size_flags_horizontal = SIZE_EXPAND_FILL
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_head.add_theme_font_size_override("font_size", 22)
	_head.add_theme_color_override("font_color", Look.GOLD)
	top.add_child(_head)
	var x := Button.new()
	x.text = "Close"
	x.pressed.connect(close)
	top.add_child(x)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_page.size_flags_horizontal = SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	scroll.add_child(_page)
	visible = false


func open(t: int) -> void:
	visible = true
	_looking = main.car.kind
	main.pause_controls(true)
	main.hold(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_tab(t)


func close() -> void:
	visible = false
	main.hold(false)
	main.pause_controls(jobs.stage in ["line_up", "count"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_tab(t: int) -> void:
	tab = t
	for i in 3:
		_tabs[i].button_pressed = i == t
	_head.text = Look.dollars(career.data.money) if career.on else "Free drive"
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	[_show_jobs, _show_garage, _show_progress][t].call()
	for c in _page.find_children("*", "Button", true, false):
		if not c.disabled:
			c.grab_focus()
			break


func _row(title: String, sub: String, right: String, button: String, on: bool, f: Callable) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Look.box(Color(0.1, 0.145, 0.21, 0.9), 10, 16))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	for l: Label in [Look.label(title, 18), Look.label(sub, 15, Look.SOFT)]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		v.add_child(l)
	if right:
		var r := Look.label(right, 20, Look.GOLD)
		r.custom_minimum_size.x = 110
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(r)
	if button:
		var b := Button.new()
		b.text = button
		b.disabled = not on
		b.custom_minimum_size = Vector2(130, 42)
		b.pressed.connect(f)
		h.add_child(b)
	_page.add_child(p)


func _title(t: String) -> void:
	_page.add_child(Look.label(t, 20, Look.SKY))


func _show_jobs() -> void:
	if jobs.job:
		_title("You are on a job")
		_row(jobs.job.title, "Giving up pays nothing", "", "Give up", true, func() -> void:
			jobs.quit_job()
			show_tab(0))
		return
	if main.on_foot:
		_title("Get back in your car to take a job")
		return
	var list := jobs.offers()
	_title("Work near you")
	for j in list:
		if j.kind in ["parcel", "express", "fare"]:
			_row(j.title, "From %s   ·   about %.1f km%s" % [j.from.name, j.km, "   ·   drive smoothly for a tip" if j.kind == "fare" else "   ·   tight on time" if j.kind == "express" else ""], Look.dollars(j.pay), "Take it", true, _take.bind(j))
	_title("Trouble")
	for j in list:
		if j.kind == "run":
			_row(j.title, "Lose every police car. Getting caught costs you a fine.", Look.dollars(j.pay), "Take it", main.police.stars == 0, _take.bind(j))
	_title("Races   (roads closed, no police)")
	for j in list:
		if j.kind == "race":
			var open: bool = not career.on or career.rank() >= j.rank
			var best: String = "   ·   best " + Jobs.clock_text(career.data.records[j.race.id]) if career.data.records.has(j.race.id) else ""
			var who: String = "%d rivals" % j.race.rivals if j.race.rivals else "gold, silver and bronze times"
			if main.net.online:
				_row(j.title, "About %.0f km against your friends" % j.km, "", "Start race", true, _friends_race.bind(Jobs.RACES.find(j.race)))
			else:
				_row(j.title, ("About %.0f km   ·   %s%s" % [j.km, who, best]) if open else "Needs: " + Career.RANKS[j.rank][0], Look.dollars(j.pay), "Race" if open else "Locked", open, _take.bind(j))


func _take(j: Dictionary) -> void:
	close()
	jobs.take(j)


func _friends_race(i: int) -> void:
	close()
	main.net.start_race(i)


func _show_garage() -> void:
	if main.on_foot or jobs.job or main.police.stars > 0:
		_title("The garage opens when you are in your car, not on a job and not wanted")
		return
	var c := career
	if c.on:
		var cost := roundi((100.0 - main.damage.health) * (6.0 + GarageCars.CARS[main.car.kind].price * 0.0008))
		_row("Repairs", "Your car is at %d%%" % main.damage.health, Look.dollars(cost) if cost else "", "Repair" if cost else "All good", cost > 0 and c.data.money > 0, func() -> void:
			# Short of cash? They take what you have, so you are never stranded.
			c.pay(mini(cost, c.data.money))
			main.damage.repair()
			show_tab(1))
	elif main.damage.health < 100.0:
		_row("Repairs", "Free in free drive", "", "Repair", true, func() -> void:
			main.damage.repair()
			show_tab(1))
	_title("Paint")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_page.add_child(h)
	for i in GarageCars.PAINTS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(70, 42)
		var s: Color = GarageCars.PAINTS[i].linear_to_srgb()
		for q in ["normal", "hover", "pressed"]:
			var sb := Look.box(s.lightened(0.15 if q == "hover" else 0.0), 8)
			sb.set_border_width_all(2)
			sb.border_color = Color(1, 1, 1, 0.35)
			b.add_theme_stylebox_override(q, sb)
		b.tooltip_text = "$120" if c.on else ""
		b.disabled = c.on and c.data.money < 120
		b.pressed.connect(func() -> void:
			if c.pay(120):
				main.repaint(i)
				show_tab(1))
		h.add_child(b)
	if c.on:
		_title("Upgrades for your %s" % GarageCars.CARS[c.data.car].name)
		for u in GarageCars.UPGRADES:
			var lv: int = int(c.mine().get(u, 0))
			var price := GarageCars.upgrade_price(c.data.car, lv)
			_row("%s   %s" % [GarageCars.UPGRADES[u][0], "●".repeat(lv) + "○".repeat(GarageCars.MOST - lv)], GarageCars.UPGRADES[u][1], "" if lv >= GarageCars.MOST else Look.dollars(price), "Full" if lv >= GarageCars.MOST else "Fit it", lv < GarageCars.MOST and c.data.money >= price, func() -> void:
				if c.pay(price):
					c.mine()[u] = lv + 1
					c.touch()
					main.use_car(c.data.car)
					show_tab(1))
	_title("Cars")
	for id in GarageCars.ORDER:
		var q: Dictionary = GarageCars.CARS[id]
		var own: bool = not c.on or c.data.cars.has(id)
		var using: bool = main.car.kind == id
		var sub := "%s   %d km/h   ·   %d kW" % [q.note, q.top, q.power]
		if own:
			_row(q.name, sub, "", "Driving" if using else "Drive it", not using, func() -> void:
				main.use_car(id)
				show_tab(1))
		elif c.rank() < q.rank:
			_row(q.name, "Needs: %s.   %s" % [Career.RANKS[q.rank][0], sub], Look.dollars(q.price), "Locked", false, func() -> void: pass)
		else:
			_row(q.name, sub, Look.dollars(q.price), "Buy", c.data.money >= q.price, func() -> void:
				if c.pay(q.price):
					c.data.cars[id] = {paint = GarageCars.ORDER.find(id), health = 100.0}
					main.use_car(id)
					show_tab(1))


func _show_progress() -> void:
	if not career.on:
		_title("Start a career from the main menu to earn money, licences and cars")
		return
	var d := career.data
	var r := career.rank()
	_title("Licence: %s" % Career.RANKS[r][0])
	_row("%d points" % d.points, "Next: %s at %d points" % Career.RANKS[r + 1] if r + 1 < Career.RANKS.size() else "You have seen it all", "", "", false, Callable())
	_title("Your career")
	var hours := int(d.seconds / 3600.0)
	_row("%d jobs done" % d.jobs, "%d parcels   ·   %d fares   ·   %d getaways   ·   arrested %d times" % [d.parcels, d.fares, d.escapes, d.busted], "", "", false, Callable())
	_row("%.1f km driven" % (d.metres / 1000.0), "%d h %02d min played" % [hours, int(d.seconds / 60.0) % 60], "", "", false, Callable())
	_row("%d of %d cars owned" % [d.cars.size(), GarageCars.ORDER.size()], "%d race wins" % d.wins, "", "", false, Callable())
	_title("Places found: %d of %d   ($150 each)" % [d.found.size(), jobs.places.size()])
	var near := jobs.places.filter(func(q: Array) -> bool: return not q[0] in d.found)
	var p: Vector3 = main.player().global_position
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[1].distance_to(p) < b[1].distance_to(p))
	for q in near.slice(0, 6):
		_row(q[0], "%.1f km away" % (q[1].distance_to(p) / 1000.0), "", "Take me", not jobs.job, func() -> void:
			close()
			main.nav.go(q[1], q[0]))
