class_name Person
extends Node3D
## A rigged, dressed person who is animated by maths instead of clips, so any speed or mix of actions blends smoothly.
## Faces +Z. Call animate() every frame with how fast they are really moving.

const SKINS := [Color(0.62, 0.40, 0.29), Color(0.55, 0.33, 0.22), Color(0.36, 0.20, 0.12), Color(0.20, 0.11, 0.07), Color(0.68, 0.46, 0.34), Color(0.48, 0.29, 0.18)]
const HAIRS := [Color(0.03, 0.02, 0.015), Color(0.10, 0.05, 0.025), Color(0.22, 0.12, 0.05), Color(0.42, 0.28, 0.12), Color(0.25, 0.25, 0.25), Color(0.02, 0.015, 0.015)]
const CLOTH := [Color(0.75, 0.75, 0.73), Color(0.04, 0.05, 0.08), Color(0.35, 0.04, 0.05), Color(0.05, 0.14, 0.32), Color(0.10, 0.25, 0.15), Color(0.55, 0.42, 0.10), Color(0.38, 0.38, 0.40), Color(0.48, 0.16, 0.10), Color(0.25, 0.45, 0.55), Color(0.5, 0.3, 0.38)]
const LEGS := [Color(0.04, 0.06, 0.12), Color(0.03, 0.03, 0.035), Color(0.28, 0.24, 0.17), Color(0.10, 0.14, 0.22), Color(0.16, 0.16, 0.17)]
const THIGH := 0.43
const SHIN := 0.415

static var _shared: Dictionary = {}

var action := ""         # "", talk, hands_up, film, cower, down, cuffed, aim, point, wave
var police := false
var height := 1.0
var phase := 0.0
var seed_used := 0       # makes the same person on a friend's computer
var last_said := ""

var _skel: Skeleton3D
var _bones: Dictionary = {}
var _now: Dictionary = {}
var _rest: Dictionary = {}
var _hips := 0.0
var _seed := 0.0
var _label: Label3D
var _say_time := 0.0


func setup(rng: RandomNumberGenerator, officer := false, hero := false) -> void:
	police = officer
	seed_used = rng.seed
	var woman := rng.randf() < 0.5 and not hero
	var model: Node3D = (preload("res://people/woman.glb") if woman else preload("res://people/man.glb")).instantiate()
	add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	_seed = rng.randf() * 100.0
	phase = rng.randf() * TAU
	height = rng.randf_range(0.94, 1.05) * (0.95 if woman else 1.01)
	model.scale = Vector3(height * rng.randf_range(0.96, 1.08), height, height)
	var hair: String = (["HairLong", "HairTail", "HairShort"] if woman else ["HairShort", "HairShort", "Cap"])[rng.randi() % 3]
	var wear: Array = ["Body", hair, "TopShort" if rng.randf() < 0.65 else "TopLong", (["Pants", "Skirt", "Shorts"] if woman else ["Pants", "Pants", "Shorts"])[rng.randi() % 3]]
	if officer:
		wear = ["Body", "Cap", "TopLong" if rng.randf() < 0.4 else "TopShort", "Pants", "Vest", "Belt"]
	elif hero:
		wear = ["Body", "HairShort", "TopLong", "Pants"]
	var look := {Skin = SKINS[rng.randi() % SKINS.size()], Hair = HAIRS[rng.randi() % HAIRS.size()], Top = CLOTH[rng.randi() % CLOTH.size()], Bottom = LEGS[rng.randi() % LEGS.size()], Shoe = [Color(0.04, 0.04, 0.045), Color(0.7, 0.7, 0.68), Color(0.16, 0.09, 0.05)][rng.randi() % 3], Cap = CLOTH[rng.randi() % CLOTH.size()]}
	if officer:
		look.merge({Top = Color(0.03, 0.05, 0.12), Bottom = Color(0.02, 0.03, 0.07), Cap = Color(0.015, 0.025, 0.07), Shoe = Color(0.02, 0.02, 0.02)}, true)
	elif hero:
		look.merge({Top = Color(0.05, 0.055, 0.065), Bottom = Color(0.05, 0.08, 0.16), Shoe = Color(0.7, 0.7, 0.68)}, true)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not String(mi.name) in wear:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
			continue
		mi.visibility_range_end = 260.0
		for i in mi.mesh.get_surface_count():
			var n := mi.mesh.surface_get_material(i).resource_name
			if look.has(n):
				mi.set_surface_override_material(i, _cloth(n, look[n]))
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		_bones[n] = i
		_rest[n] = _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		_now[n] = Vector3.ZERO
	_hips = _skel.get_bone_rest(_bones.hips).origin.y


func _cloth(part: String, c: Color) -> Material:
	var k := part + c.to_html()
	if not _shared.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c.linear_to_srgb()
		m.roughness = 0.55 if part in ["Skin", "Hair", "Shoe"] else 0.9
		if part == "Skin":
			m.rim_enabled = true
			m.rim = 0.15
		_shared[k] = m
	return _shared[k]


## Shows a short line above their head.
func say(text: String, seconds := 2.6) -> void:
	if _label == null:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.position.y = 2.05
		_label.pixel_size = 0.0032
		_label.font_size = 56
		_label.outline_size = 16
		_label.visibility_range_end = 32.0
		add_child(_label)
	_label.text = text
	last_said = text
	_label.visible = true
	_say_time = seconds


func is_talking() -> bool:
	return _say_time > 0.0


func animate(delta: float, speed: float) -> void:
	if _say_time > 0.0:
		_say_time -= delta
		if _say_time <= 0.0:
			_label.visible = false
	var t := Time.get_ticks_msec() * 0.001 + _seed
	var v := absf(speed)
	var run := smoothstep(2.0, 4.2, v)
	var move := smoothstep(0.05, 0.6, v)
	phase = fposmod(phase + v / maxf(lerpf(0.72 + v * 0.5, 1.15 + v * 0.42, run), 0.3) * TAU * delta * signf(speed + 0.001), TAU)
	var p := {}
	var swing := move * lerpf(0.30 + 0.10 * minf(v, 1.8), 0.74, run)
	var knee := move * lerpf(0.95, 1.75, run)
	for s in [["_l", 0.0, 1.0], ["_r", PI, -1.0]]:
		var a: float = phase + s[1]
		var thigh := -swing * sin(a) - 0.16 * run
		var k := 0.05 + 0.13 * move + knee * pow(maxf(0.0, cos(a + 0.35)), 1.5)
		p["thigh" + s[0]] = Vector3(thigh, 0, 0.02 * s[2])
		p["shin" + s[0]] = Vector3(k, 0, 0)
		p["foot" + s[0]] = Vector3(clampf(-(thigh + k) * 0.75, -0.5, 0.45) * (1.0 - 0.3 * run) + 0.3 * move * maxf(0.0, -sin(a)), 0, 0)
		p["upper_arm" + s[0]] = Vector3(swing * 0.9 * sin(a) + 0.04, 0, -0.06 * s[2] + 0.03 * sin(t * 1.4) * s[2] * (1.0 - move))
		p["fore_arm" + s[0]] = Vector3(-lerpf(0.18 + 0.2 * move, 1.45, run) - 0.15 * move * sin(a), 0, 0)
		p["hand" + s[0]] = Vector3.ZERO
	p.hips = Vector3(0, 0.10 * move * sin(phase), 0)
	p.spine = Vector3(0.02 + 0.07 * run, -0.10 * move * sin(phase), 0.02 * sin(t * 0.7) * (1.0 - move))
	p.chest = Vector3(0.015 * sin(t * 1.6) + 0.08 * run, -0.12 * move * sin(phase), 0)
	p.neck = Vector3(-0.05 * run, 0.06 * move * sin(phase), 0)
	p.head = Vector3(0.04 * sin(t * 0.5) - 0.06 * run, 0.32 * sin(t * 0.37) * (1.0 - move) + 0.06 * sin(t * 0.6), 0)
	_act(p, t)
	var rate := 1.0 - exp(-14.0 * delta)
	for b in p:
		_now[b] = _now[b].lerp(p[b], rate)
		_skel.set_bone_pose_rotation(_bones[b], _rest[b] * Quaternion.from_euler(_now[b]))
	# Keep the lower foot on the ground.
	var left: float = THIGH * cos(_now.thigh_l.x) + SHIN * cos(_now.thigh_l.x + _now.shin_l.x)
	var right: float = THIGH * cos(_now.thigh_r.x) + SHIN * cos(_now.thigh_r.x + _now.shin_r.x)
	var drop := maxf(left, right) - THIGH - SHIN + 0.05 * run * absf(cos(phase))
	_skel.set_bone_pose_position(_bones.hips, Vector3(0, _hips + clampf(drop, -0.6, 0.1), 0))


func _act(p: Dictionary, t: float) -> void:
	match action:
		"talk":
			p.upper_arm_r = Vector3(-0.35 - 0.15 * sin(t * 2.3), 0, 0.12)
			p.fore_arm_r = Vector3(-1.15 - 0.35 * sin(t * 3.1), 0.3 * sin(t * 1.9), 0)
			p.fore_arm_l = Vector3(-0.5 - 0.25 * sin(t * 1.3), 0, 0)
			p.head = Vector3(0.08 * sin(t * 2.7), 0.1 * sin(t * 1.1), 0)
		"hands_up":
			for s in [["_l", 1.0], ["_r", -1.0]]:
				p["upper_arm" + s[0]] = Vector3(-0.35, 0, 1.75 * s[1])
				p["fore_arm" + s[0]] = Vector3(0, 0, 1.15 * s[1])
		"cower":
			p.spine.x = 0.55
			p.chest.x = 0.35
			p.head = Vector3(0.45, 0, 0)
			for s in [["_l", 1.0], ["_r", -1.0]]:
				p["upper_arm" + s[0]] = Vector3(-1.9, 0, 0.35 * s[1])
				p["fore_arm" + s[0]] = Vector3(-2.1, 0, 0)
				p["thigh" + s[0]] = Vector3(-0.95, 0, 0.06 * s[1])
				p["shin" + s[0]] = Vector3(1.5, 0, 0)
				p["foot" + s[0]] = Vector3(-0.5, 0, 0)
		"film":
			p.upper_arm_r = Vector3(-1.25, 0, 0.18)
			p.fore_arm_r = Vector3(-0.75, 0, 0)
			p.head = Vector3(0.02, -0.08, 0)
		"point":
			p.upper_arm_r = Vector3(-1.5, 0, 0)
			p.fore_arm_r = Vector3(-0.05, 0, 0)
		"wave":
			p.upper_arm_r = Vector3(-0.3, 0, -1.9)
			p.fore_arm_r = Vector3(0, 0, -0.7 + 0.45 * sin(t * 8.0))
		"aim":
			for s in [["_l", 1.0], ["_r", -1.0]]:
				p["upper_arm" + s[0]] = Vector3(-1.45, 0, -0.28 * s[1])
				p["fore_arm" + s[0]] = Vector3(-0.15, 0, 0)
		"cuffed":
			for s in [["_l", 1.0], ["_r", -1.0]]:
				p["upper_arm" + s[0]] = Vector3(0.55, 0, 0.05 * s[1])
				p["fore_arm" + s[0]] = Vector3(-0.25, 0, -0.65 * s[1])
			p.head = Vector3(0.35, 0, 0)
		"down":
			for s in [["_l", 1.0, 0.3], ["_r", -1.0, 0.9]]:
				p["upper_arm" + s[0]] = Vector3(-0.3 * s[2], 0, 0.9 * s[1] * s[2])
				p["fore_arm" + s[0]] = Vector3(-0.7 * s[2], 0, 0)
				p["thigh" + s[0]] = Vector3(-0.55 * s[2], 0, 0.18 * s[1])
				p["shin" + s[0]] = Vector3(0.9 * s[2], 0, 0)
				p["foot" + s[0]] = Vector3(0.35, 0, 0)
			p.head = Vector3(0.1, 0.4, 0)
