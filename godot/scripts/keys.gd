class_name Keys
extends RefCounted
## Names of the controls, extra controls added since the first version, and changing which key does what.

const EXTRA := {pause = [KEY_ESCAPE, 6], jobs = [KEY_Y, 11], garage = [KEY_V, 13], radio = [KEY_U, 14], photo_mode = [KEY_O, -1], full_screen = [KEY_F11, -1]}
const NAMES := [["accelerate", "Accelerate"], ["reverse", "Brake and reverse"], ["steer_left", "Steer left"], ["steer_right", "Steer right"], ["handbrake", "Handbrake"], ["horn", "Horn"], ["change_camera", "Camera"], ["enter_exit", "Get in or out"], ["reset_car", "Back to the road"], ["jobs", "Jobs"], ["garage", "Garage"], ["open_map", "Map and sat nav"], ["radio", "Radio station"], ["photo_mode", "Photo mode"], ["sprint", "Run (on foot)"], ["jump", "Jump (on foot)"], ["interact", "Talk (on foot)"], ["surrender", "Hands up (on foot)"], ["go_to_friend", "Go to a friend"], ["mute", "Mute"], ["toggle_night", "Day or night (free drive)"], ["change_weather", "Weather (free drive)"]]


static func add_extra() -> void:
	for a in EXTRA:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		var k := InputEventKey.new()
		k.physical_keycode = EXTRA[a][0]
		InputMap.action_add_event(a, k)
		if EXTRA[a][1] >= 0:
			var j := InputEventJoypadButton.new()
			j.button_index = EXTRA[a][1]
			InputMap.action_add_event(a, j)
	if not InputMap.action_get_events("open_map").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton):
		var b := InputEventJoypadButton.new()
		b.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event("open_map", b)


static func first_key(action: String) -> InputEventKey:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return e
	return null


static func key_name(action: String) -> String:
	var e := first_key(action)
	if e == null:
		return "-"
	var code := e.physical_keycode if e.physical_keycode else e.keycode
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code)


## Gives the action a new main key. If another control had it, that one gets the old key.
static func change(action: String, code: Key) -> void:
	var mine := first_key(action)
	if mine == null:
		return
	var old := mine.physical_keycode if mine.physical_keycode else mine.keycode
	var walking := ["sprint", "jump", "interact", "surrender"]
	for n in NAMES:
		if n[0] == action or (n[0] in walking) != (action in walking):
			continue
		var e := first_key(n[0])
		if e and (e.physical_keycode if e.physical_keycode else e.keycode) == code:
			_put(n[0], e, old)
	_put(action, mine, code)


static func _put(action: String, was: InputEventKey, code: Key) -> void:
	var all := InputMap.action_get_events(action)
	InputMap.action_erase_events(action)
	for e in all:
		if e == was:
			var k := InputEventKey.new()
			k.physical_keycode = code
			InputMap.action_add_event(action, k)
		else:
			InputMap.action_add_event(action, e)


static func load_from(cfg: ConfigFile) -> void:
	for n in NAMES:
		var v: Variant = cfg.get_value("keys", n[0], 0)
		if v is int and v > 0:
			var e := first_key(n[0])
			if e:
				_put(n[0], e, v)


static func save_to(cfg: ConfigFile) -> void:
	for n in NAMES:
		var e := first_key(n[0])
		if e:
			cfg.set_value("keys", n[0], int(e.physical_keycode if e.physical_keycode else e.keycode))


static func reset(cfg: ConfigFile) -> void:
	InputMap.load_from_project_settings()
	add_extra()
	if cfg.has_section("keys"):
		cfg.erase_section("keys")
