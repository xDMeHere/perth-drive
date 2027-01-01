class_name GameMenu
extends ColorRect
## Title screen and pause menu: career, free drive, friends, settings and controls. Esc opens it.

const FILE := "user://settings.cfg"
const QUALITY := ["Low", "Medium", "High"]

var main: Node3D
var net: Net
var quality := 2
var full := false
var started := false         # past the title screen
var levels := {all = 0.9, music = 0.5, sounds = 1.0}
var damage := true
var voice := true
var _name := LineEdit.new()
var _address := LineEdit.new()
var _status := Label.new()
var _title := Label.new()
var _sub := Label.new()
var _pages := {}
var _page := ""
var _career := Button.new()
var _fresh := Button.new()
var _free := Button.new()
var _resume := Button.new()
var _leave := Button.new()
var _copy := Button.new()
var _quality := Button.new()
var _full := Button.new()
var _damage := Button.new()
var _voice := Button.new()
var _invert := Button.new()
var _to_title := Button.new()
var _keys := {}
var _waiting := ""           # control waiting for its new key
var _sure := false
var _cfg := ConfigFile.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS
	color = Color(0.01, 0.025, 0.05, 0.35)
	_cfg.load(FILE)
	Keys.load_from(_cfg)
	# A dark strip on the left holds the menu; the city shows on the right.
	var strip := ColorRect.new()
	strip.color = Color(0.015, 0.03, 0.055, 0.82)
	add_child(strip)
	strip.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	strip.offset_right = 640
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	box.offset_left = 64
	box.offset_right = 576
	box.offset_top = 56
	box.offset_bottom = -28
	_title.text = "PERTH DRIVE"
	_title.add_theme_font_size_override("font_size", 64)
	box.add_child(_title)
	_sub.add_theme_font_size_override("font_size", 19)
	_sub.add_theme_color_override("font_color", Look.GOLD)
	box.add_child(_sub)
	_make_main(_new_page(box, "main"))
	_make_friends(_new_page(box, "friends"))
	_make_settings(_new_page(box, "settings"))
	_make_controls(_new_page(box, "controls"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 76
	_status.add_theme_font_size_override("font_size", 17)
	_status.add_theme_color_override("font_color", Look.SOFT)
	box.add_child(_status)
	net.status.connect(func(t: String) -> void:
		_status.text = t
		if not visible:
			main.show_message(t, 5.0)
		elif t == "You are in":
			close())
	net.changed.connect(_refresh)
	set_quality(int(_cfg.get_value("picture", "quality", 2)))
	full = bool(_cfg.get_value("picture", "full", false))
	if full and main.playing:
		set_full(true)
	for k in levels:
		levels[k] = clampf(float(_cfg.get_value("sound", k, levels[k])), 0.0, 1.0)
	_levels()
	_refresh()
	visible = false


func _new_page(box: Control, n: String) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	s.add_child(v)
	box.add_child(s)
	_pages[n] = s
	return v


func _make_main(p: VBoxContainer) -> void:
	_button(p, _resume, "Back to the game", close)
	_button(p, _career, "", func() -> void:
		main.start_career(false)
		close())
	_button(p, _fresh, "", func() -> void:
		if Career.saved() and not _sure:
			_sure = true
			_refresh()
			return
		_sure = false
		main.start_career(true)
		close())
	_button(p, _free, "Free drive: every car, no rules", func() -> void:
		main.start_free()
		close()
		main.big_map.open(true))
	_button(p, Button.new(), "Play with friends", show_page.bind("friends"))
	_button(p, Button.new(), "Settings", show_page.bind("settings"))
	_button(p, Button.new(), "Controls", show_page.bind("controls"))
	_button(p, _to_title, "Save and go to the title screen", func() -> void:
		main.to_title()
		open())
	_button(p, Button.new(), "Quit", func() -> void:
		_save()
		main.career.save()
		get_tree().quit())


func _make_friends(p: VBoxContainer) -> void:
	_button(p, Button.new(), "Back", show_page.bind("main"))
	_field(p, "Your name", _name, _cfg.get_value("player", "name", "Player"), 16)
	_button(p, Button.new(), "Host online (asks your router to let friends in)", func() -> void:
		_save()
		_ready_to_share()
		if net.host():
			net.open_router())
	_button(p, Button.new(), "Host on my Wi-Fi only", func() -> void:
		_save()
		_ready_to_share()
		net.host())
	_button(p, _copy, "", func() -> void:
		DisplayServer.clipboard_set(net.code)
		_copy.text = "Copied %s" % net.code)
	_field(p, "Friend's join code", _address, _cfg.get_value("player", "address", ""), 64)
	_button(p, Button.new(), "Join a friend", func() -> void:
		_save()
		_ready_to_share()
		net.join(_address.text))
	_button(p, _leave, "Leave the shared game", func() -> void: net.leave("You left the shared game"))


func _make_settings(p: VBoxContainer) -> void:
	_button(p, Button.new(), "Back", show_page.bind("main"))
	_button(p, _quality, "", func() -> void:
		set_quality((quality + 1) % 3)
		_save())
	_button(p, _full, "", func() -> void: set_full(not full))
	damage = bool(_cfg.get_value("game", "damage", true))
	_button(p, _damage, "", func() -> void:
		damage = not damage
		_save()
		_refresh())
	voice = bool(_cfg.get_value("game", "voice", true))
	_button(p, _voice, "", func() -> void:
		voice = not voice
		_save()
		_refresh())
	main.camera.invert = bool(_cfg.get_value("game", "invert", false))
	_button(p, _invert, "", func() -> void:
		main.camera.invert = not main.camera.invert
		_save()
		_refresh())
	for k in [["all", "Volume"], ["music", "Radio"], ["sounds", "Cars and city"]]:
		_slider(p, k[1], clampf(float(_cfg.get_value("sound", k[0], levels[k[0]])), 0.0, 1.0), func(v: float) -> void:
			levels[k[0]] = v
			_levels()
			_save())
	main.camera.mouse_speed = 0.0028 * clampf(float(_cfg.get_value("game", "mouse", 0.5)), 0.05, 1.0) * 2.0
	_slider(p, "Mouse speed", main.camera.mouse_speed / 0.0056, func(v: float) -> void:
		main.camera.mouse_speed = 0.0056 * maxf(v, 0.05)
		_save())


func _make_controls(p: VBoxContainer) -> void:
	_button(p, Button.new(), "Back", show_page.bind("main"))
	p.add_child(Look.label("Click a key to change it. A gamepad works too.", 16, Look.SOFT))
	for n in Keys.NAMES:
		var h := HBoxContainer.new()
		var l := Look.label(n[1], 17)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 36)
		b.pressed.connect(func() -> void:
			_waiting = n[0]
			b.text = "Press a key")
		h.add_child(b)
		p.add_child(h)
		_keys[n[0]] = b
	_button(p, Button.new(), "Put all the keys back", func() -> void:
		Keys.reset(_cfg)
		_save(false)
		_refresh())


func _input(e: InputEvent) -> void:
	if _waiting == "" or not visible or not e is InputEventKey or not e.pressed:
		return
	get_viewport().set_input_as_handled()
	if e.physical_keycode != KEY_ESCAPE:
		Keys.change(_waiting, e.physical_keycode)
		_save()
	_waiting = ""
	_refresh()


func _button(box: Control, b: Button, text: String, f: Callable) -> void:
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 46
	b.pressed.connect(f)
	box.add_child(b)


func _field(box: Control, label: String, f: LineEdit, value: String, most: int) -> void:
	var row := HBoxContainer.new()
	var l := Look.label(label, 17)
	l.custom_minimum_size.x = 170
	f.text = value
	f.max_length = most
	f.size_flags_horizontal = SIZE_EXPAND_FILL
	f.custom_minimum_size.y = 42
	row.add_child(l)
	row.add_child(f)
	box.add_child(row)


func _slider(box: Control, label: String, value: float, f: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Look.label(label, 17)
	l.custom_minimum_size.x = 170
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.custom_minimum_size.y = 36
	s.value_changed.connect(f)
	row.add_child(l)
	row.add_child(s)
	box.add_child(row)


func _levels() -> void:
	for k in [["all", "Master"], ["music", "Music"], ["sounds", "Sounds"]]:
		var i := AudioServer.get_bus_index(k[1])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(levels[k[0]], 0.0001)))


## Joining or hosting straight from the title screen drives the free car.
func _ready_to_share() -> void:
	if not started:
		main.start_free()
		_mark_started()


func _mark_started() -> void:
	started = true
	_refresh()


func _refresh() -> void:
	_leave.visible = net.online
	_copy.visible = net.online and multiplayer.is_server() and net.code != ""
	_copy.text = "Copy the join code: %s" % net.code
	_resume.visible = started
	_career.visible = not started and Career.saved()
	_career.text = "Continue career"
	_fresh.visible = not started
	_fresh.text = "Really start again? Your career will be replaced" if _sure else "New career"
	_free.visible = not started
	_to_title.visible = started and not net.online
	_to_title.text = "Save and go to the title screen" if main.career.on else "Go to the title screen"
	_sub.text = "Paused" if started and not net.online else "Jobs, races and trouble in a real city" if not started else "You are playing with friends"
	_quality.text = "Picture quality: %s" % QUALITY[quality]
	_full.text = "Full screen: %s" % ("on" if full else "off")
	_damage.text = "Car damage: %s" % ("on" if damage else "off")
	_voice.text = "Sat nav voice: %s" % ("on" if voice else "off")
	_invert.text = "Look up and down: %s" % ("reversed" if main.camera.invert else "normal")
	for a in _keys:
		_keys[a].text = Keys.key_name(a)


func _save(keys := true) -> void:
	net.my_name = _name.text.strip_edges() if _name.text.strip_edges() else "Player"
	_cfg.set_value("player", "name", net.my_name)
	_cfg.set_value("player", "address", _address.text.strip_edges())
	_cfg.set_value("picture", "quality", quality)
	_cfg.set_value("picture", "full", full)
	_cfg.set_value("game", "damage", damage)
	_cfg.set_value("game", "voice", voice)
	_cfg.set_value("game", "invert", main.camera.invert)
	_cfg.set_value("game", "mouse", main.camera.mouse_speed / 0.0056)
	for k in levels:
		_cfg.set_value("sound", k, levels[k])
	if keys:
		Keys.save_to(_cfg)
	_cfg.save(FILE)
	main.nav.speak = voice and main.playing


func set_full(on: bool) -> void:
	full = on
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED
	_save()
	_refresh()


func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	_quality.text = "Picture quality: %s" % QUALITY[quality]
	var v := get_viewport()
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X][quality]
	v.scaling_3d_scale = [0.67, 0.85, 1.0][quality]
	main.world.env.ssao_enabled = quality == 2
	main.world.env.glow_enabled = quality > 0
	main.world.sun.directional_shadow_max_distance = [110.0, 230.0, 420.0][quality]
	main.world.south.load_within = [550.0, 700.0, 800.0][quality]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096][quality], true)


func show_page(n: String) -> void:
	_page = n
	_waiting = ""
	_sure = false
	for k in _pages:
		_pages[k].visible = k == n
	_refresh()
	for b in _pages[n].find_children("*", "Button", true, false):
		if b.visible:
			b.grab_focus()
			break


func open() -> void:
	visible = true
	main.pause_controls(true)
	if started:
		main.hold(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_page("main")


## Esc: one step back, or back to the game.
func back() -> void:
	if _page != "main":
		show_page("main")
	elif started:
		close()


func close() -> void:
	_save()
	_mark_started()
	visible = false
	main.hold(false)
	main.pause_controls(main.jobs.stage in ["line_up", "count"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
