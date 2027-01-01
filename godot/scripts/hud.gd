class_name GameHud
extends Control
## Everything drawn over the game while you play: speedometer, damage, money, licence, the running job, results and pop-ups.

var main: Node3D
var career: Career
var jobs: Jobs
var lesson := ""             # the current tip for new players
var _pops: Array = []        # [text, colour, seconds left]
var _result := {}
var _shown_money := 0.0
var _ping := AudioStreamPlayer.new()
var _cash := AudioStreamPlayer.new()
var _flash := 0.0
var _drift := 0.0
var _drift_show := 0.0
var _smooth := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_ping.stream = load("res://sound/ping.wav")
	_cash.stream = load("res://sound/cash.wav")
	_ping.volume_db = -9.0
	_cash.volume_db = -7.0
	add_child(_ping)
	add_child(_cash)
	career.earned.connect(func(n: int, why: String) -> void:
		if n > 0:
			_cash.play()
			pop("+%s  %s" % [Look.dollars(n), why], Look.GOLD))
	career.promoted.connect(func(r: int) -> void:
		main.show_message("LICENCE: %s" % Career.RANKS[r][0].to_upper(), 5.0)
		pop("New jobs and cars are open to you", Look.GOOD))
	jobs.finished.connect(_on_finished)
	_shown_money = career.data.money


func ping() -> void:
	_ping.play()


func hurt() -> void:
	_flash = 0.5


func pop(text: String, c := Color.WHITE) -> void:
	_pops.append([text, c, 4.0])
	if _pops.size() > 4:
		_pops.pop_front()


func _on_finished(won: bool, title: String, lines: Array) -> void:
	_result = {won = won, title = title, lines = lines, left = 5.5}


func _process(delta: float) -> void:
	for p in _pops.duplicate():
		p[2] -= delta
		if p[2] <= 0.0:
			_pops.erase(p)
	if _result:
		_result.left -= delta
		if _result.left <= 0.0:
			_result = {}
	_flash = maxf(_flash - delta, 0.0)
	_shown_money = lerpf(_shown_money, career.data.money, 1.0 - exp(-7.0 * delta))
	_smooth = lerpf(_smooth, absf(main.car.speed()) * 3.6, 1.0 - exp(-14.0 * delta))
	_score(delta)
	queue_redraw()


## Long, clean slides pay a little.
func _score(delta: float) -> void:
	_drift_show -= delta
	var car: PerthCar = main.car
	var v := car.linear_velocity
	var local := car.global_basis.inverse() * v
	if not main.on_foot and car.wheels_on_ground() > 2 and v.length() > 9.0 and absf(atan2(local.x, maxf(local.z, 0.1))) > 0.22 and jobs.stage != "carry":
		_drift += v.length() * delta
		_drift_show = 0.7
	elif _drift > 0.0 and _drift_show < 0.0:
		if _drift > 45.0 and career.on:
			career.earn(roundi(_drift * 0.4), 1, "%d m drift" % _drift)
		_drift = 0.0


func spoil_drift() -> void:
	_drift = 0.0


func _text(p: Vector2, t: String, px: int, c := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var f := get_theme_default_font()
	draw_string_outline(f, p, t, align, w, px, 6, Color(0, 0, 0, 0.55 * c.a))
	draw_string(f, p, t, align, w, px, c)


func _draw() -> void:
	if not main.on_foot:
		_gauge(Vector2(size.x - 150, size.y - 140))
	if career.on:
		_wallet()
	if jobs.job:
		_job_card()
	elif lesson != "":
		_lesson()
	var y := size.y * 0.33
	for p in _pops:
		_text(Vector2(0, y), p[0], 21, Color(p[1], clampf(p[2], 0.0, 1.0)), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24)
		y += 30
	if _drift > 20.0:
		_text(Vector2(0, size.y * 0.72), "DRIFT  %d m" % _drift, 30, Look.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if jobs.line != "":
		var who: String = jobs.job.get("who", "")
		_text(Vector2(0, size.y - 92), "%s:  %s" % [who, jobs.line] if who else jobs.line, 24, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if jobs.stage == "count":
		var n := ceili(jobs.count - 0.6)
		_text(Vector2(0, size.y * 0.42), str(n) if n > 0 else "READY", 150, Look.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _result:
		_result_card()
	if _flash > 0.0:
		for i in 5:
			draw_rect(Rect2(Vector2.ONE * i * 9.0, size - Vector2.ONE * i * 18.0), Color(1, 0.1, 0.05, _flash * (0.5 - i * 0.09)), false, 9.0)


func _gauge(c: Vector2) -> void:
	var car: PerthCar = main.car
	var r := 104.0
	var top := 320.0 if car.top_speed_kmh > 230.0 else 240.0
	var a0 := deg_to_rad(140.0)
	var a1 := deg_to_rad(400.0)
	draw_circle(c, r + 12.0, Color(0.03, 0.045, 0.07, 0.72), true, -1.0, true)
	draw_arc(c, r, a0, a1, 64, Color(1, 1, 1, 0.16), 9.0, true)
	var k := clampf(_smooth / top, 0.0, 1.0)
	if k > 0.005:
		draw_arc(c, r, a0, lerpf(a0, a1, k), 64, Look.SKY.lerp(Look.BAD, smoothstep(0.55, 1.0, k)), 9.0, true)
	var step := 40
	for s in range(0, int(top) + 1, step):
		var a := lerpf(a0, a1, s / top)
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * (r - 9.0), c + d * (r - 17.0), Color(1, 1, 1, 0.75), 2.0, true)
		_plain(c + d * (r - 30.0) + Vector2(-16, 5), str(s), 12, Look.SOFT, HORIZONTAL_ALIGNMENT_CENTER, 32)
	_plain(c + Vector2(-70, 16), "%d" % roundi(_smooth), 54, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 140)
	_plain(c + Vector2(-70, 38), "km/h", 15, Look.SOFT, HORIZONTAL_ALIGNMENT_CENTER, 140)
	_plain(c + Vector2(-70, 64), "R" if car.speed() < -0.8 else str(main.get_node("Car/Sound").gear()), 24, Look.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 140)
	# Car health under the dial.
	var h: float = main.damage.health / 100.0
	var b := Rect2(c + Vector2(-58, 80), Vector2(116, 8))
	draw_rect(b, Color(1, 1, 1, 0.16))
	draw_rect(Rect2(b.position, Vector2(b.size.x * h, 8)), Look.GOOD if h > 0.6 else Look.GOLD if h > 0.3 else Look.BAD)


func _plain(p: Vector2, t: String, px: int, c: Color, align: HorizontalAlignment, w: float) -> void:
	draw_string(get_theme_default_font(), p, t, align, w, px, c)


func _wallet() -> void:
	var at := Vector2(24, 20)
	draw_style_box(Look.box(Color(0.03, 0.045, 0.07, 0.72), 12), Rect2(at, Vector2(270, 74)))
	_plain(at + Vector2(16, 34), Look.dollars(roundi(_shown_money)), 28, Look.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 240)
	_plain(at + Vector2(16, 34), Career.RANKS[career.rank()][0], 15, Look.SOFT, HORIZONTAL_ALIGNMENT_RIGHT, 238)
	draw_rect(Rect2(at + Vector2(16, 52), Vector2(238, 7)), Color(1, 1, 1, 0.16))
	draw_rect(Rect2(at + Vector2(16, 52), Vector2(238 * career.progress(), 7)), Look.SKY)


func _job_card() -> void:
	if main.get_node("HUD/Help").visible:
		return
	var j: Dictionary = jobs.job
	var at := Vector2(24, 106)
	var rows := []
	var gold := Look.GOLD
	match jobs.stage:
		"fetch":
			rows.append(["Pick up at %s" % j.from.name, Color.WHITE])
			rows.append(["Stop in the light", Look.SOFT])
		"carry":
			rows.append(["Take %s to %s" % [j.get("who", "it"), j.to.name], Color.WHITE])
			if j.kind == "fare":
				rows.append(["Comfort %d%%" % jobs.comfort, Look.GOOD if jobs.comfort > 60.0 else gold if jobs.comfort > 30.0 else Look.BAD])
			if jobs.clock > 0.0:
				rows.append(["Time left  " + Jobs.clock_text(jobs.clock), Color.WHITE if jobs.clock > 20.0 else Look.BAD])
			else:
				rows.append(["Running late", Look.BAD])
		"line_up":
			rows.append(["Getting to the start line...", Color.WHITE])
		"race", "count":
			rows.append(["Time  " + Jobs.clock_text(jobs.clock), Color.WHITE])
			if jobs.rivals:
				rows.append(["Position  %d of %d" % [maxi(jobs.position_now, 1), jobs.rivals.size() + 1], gold])
			rows.append(["Gate  %d of %d" % [jobs.gate, jobs.gates.size()], Look.SOFT])
			if career.data.records.has(j.race.id) and career.on:
				rows.append(["Your best  " + Jobs.clock_text(career.data.records[j.race.id]), Look.SOFT])
		"run":
			rows.append(["Get out of sight and stay hidden", Color.WHITE])
	draw_style_box(Look.box(Color(0.03, 0.045, 0.07, 0.72), 12), Rect2(at, Vector2(400, 48 + rows.size() * 25)))
	_plain(at + Vector2(16, 28), j.title, 18, gold, HORIZONTAL_ALIGNMENT_LEFT, 370)
	var y := 54.0
	for r in rows:
		_plain(at + Vector2(16, y), r[0], 17, r[1], HORIZONTAL_ALIGNMENT_LEFT, 370)
		y += 25


func _lesson() -> void:
	var w := 720.0
	var at := Vector2((size.x - w) / 2, size.y - 150)
	draw_style_box(Look.box(Color(0.03, 0.045, 0.07, 0.8), 12), Rect2(at, Vector2(w, 52)))
	_plain(at + Vector2(0, 33), lesson, 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)


func _result_card() -> void:
	var a := clampf(minf(_result.left, 5.5 - _result.left + 0.1) * 3.0, 0.0, 1.0)
	var w := 560.0
	var at := Vector2((size.x - w) / 2, size.y * 0.24)
	draw_style_box(Look.box(Color(0.03, 0.045, 0.07, 0.88 * a), 16), Rect2(at, Vector2(w, 96 + _result.lines.size() * 32)))
	_plain(at + Vector2(0, 62), _result.title, 44, Color(Look.GOLD if _result.won else Look.BAD, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	var y := 104.0
	for l in _result.lines:
		_plain(at + Vector2(0, y), l, 21, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, w)
		y += 32
