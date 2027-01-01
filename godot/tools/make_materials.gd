extends SceneTree
## Saves the suburb materials and tree meshes. Run once after the textures change:  Godot --headless --path godot -s tools/make_materials.gd

const T := "res://south/tex/"
const M := "res://south/mat/"


func _surface(name: String, albedo: String, normal := "", bump := 1.0, rough := 0.85, glass := false, night := "") -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://south/surface.gdshader")
	m.set_shader_parameter("albedo_tex", load(albedo))
	m.set_shader_parameter("bump", bump if normal else 0.0)
	if normal:
		m.set_shader_parameter("normal_tex", load(normal))
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("glass", glass)
	if night:
		m.set_shader_parameter("night_tex", load(night))
	m.resource_name = name
	assert(ResourceSaver.save(m, M + name + ".tres") == OK)


func _init() -> void:
	var u := ShaderMaterial.new()
	u.shader = load("res://map/urban.gdshader")
	u.set_shader_parameter("pavers", load("res://map/perth_visual_paving.png"))
	u.set_shader_parameter("tar", load(T + "asphalt_s.png"))
	u.set_shader_parameter("concrete", load(T + "concrete.png"))
	ResourceSaver.save(u, "res://map/urban.tres")
	for n in ["brick_red", "brick_cream", "render"]:
		_surface(n, T + n + ".png", T + n + "_n.png", 1.0, 0.85, true)
		_surface(n + "_plain", T + n + "_plain.png", T + n + "_plain_n.png")
	_surface("rooftile", T + "rooftile.png", T + "rooftile_n.png", 1.0, 0.7)
	_surface("fence", T + "fence.png", T + "fence_n.png", 1.0, 0.5)
	_surface("path", T + "path.png", T + "path_n.png", 0.8, 0.9)
	_surface("concrete", T + "concrete.png", T + "concrete_n.png", 0.8, 0.9)
	_surface("rail", T + "rail.png", T + "rail_n.png", 1.0, 0.95)
	_surface("asphalt", T + "asphalt_s.png", T + "asphalt_n.png", 0.25, 0.88)
	for i in range(1, 5):
		_surface("road%d" % i, "res://map/perth_visual_road_%dlane.png" % i, "", 1.0, 0.88)
	_surface("roof", "res://map/perth_visual_roof.png", "", 1.0, 0.9)
	var fronts: Dictionary = load("res://scripts/fronts.gd").KINDS
	for k in ["shop", "band", "resi", "punch"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://map/facade.gdshader")
		m.set_shader_parameter("cell", Vector2(fronts[k][0], 3.6 if k == "shop" else fronts[k][1]))
		m.set_shader_parameter("solid", Vector2(fronts[k][2], fronts[k][3]))
		m.set_shader_parameter("mirror", fronts[k][4])
		m.set_shader_parameter("shop", k == "shop")
		m.set_shader_parameter("homes", k == "resi")
		ResourceSaver.save(m, M + "facade_" + k + ".tres")
	for k in ["metal"]:
		_surface("facade_" + k, ("res://south/tex/facade_metal.png" if k == "metal" else "res://map/perth_visual_facade_%s.png" % k), "", 1.0, 0.45, false, "res://map/night/night_%s.png" % k)
	for p in [["plain", 0.6, 0.0], ["far_building", 0.9, 0.0], ["rail_steel", 0.4, 0.6]]:
		var s := StandardMaterial3D.new()
		s.vertex_color_use_as_albedo = true
		s.roughness = p[1]
		s.metallic = p[2]
		if p[0] == "rail_steel":
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s.albedo_color.a = 0.45
		ResourceSaver.save(s, M + p[0] + ".tres")
	var pool := StandardMaterial3D.new()
	pool.albedo_color = Color(0.12, 0.55, 0.68)
	pool.roughness = 0.06
	ResourceSaver.save(pool, M + "pool.tres")
	var far := ShaderMaterial.new()
	far.shader = load("res://south/far.gdshader")
	far.set_shader_parameter("picture", load(T + "far_map.png"))
	ResourceSaver.save(far, M + "far.tres")
	var g := ShaderMaterial.new()
	g.shader = load("res://south/ground.gdshader")
	for k in [["verge", "verge"], ["lawn", "lawn"], ["paved", "asphalt_s"], ["sand", "sand"], ["bush", "bush"]]:
		g.set_shader_parameter(k[0], load(T + k[1] + ".png"))
	ResourceSaver.save(g, M + "ground.tres")
	# trees and lamp
	var mats := {}
	for lod in ["near", "mid"]:
		for l in [true, false]:
			var m := ShaderMaterial.new()
			m.shader = load("res://nature/tree.gdshader")
			m.set_shader_parameter("albedo_tex", load(T + ("leaves" if l else "bark") + ".png"))
			m.set_shader_parameter("leaves", l)
			m.set_shader_parameter("from", 75.0 if lod == "mid" else 0.0)
			m.set_shader_parameter("to", 1500.0 if lod == "mid" else 75.0)
			var path := "res://nature/%s_%s.tres" % ["leaf" if l else "bark", lod]
			ResourceSaver.save(m, path)
			mats[lod + str(l)] = load(path)
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color(0.56, 0.58, 0.59)
	pole.metallic = 0.7
	pole.roughness = 0.45
	ResourceSaver.save(pole, "res://nature/pole.tres")
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.9, 0.9, 0.85)
	glow.emission_enabled = true
	glow.emission = Color(1, 0.85, 0.62)
	glow.emission_energy_multiplier = 0.0
	ResourceSaver.save(glow, "res://nature/glow.tres")
	var scene: Node = load("res://nature/nature.glb").instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var mesh := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(i))
			var was := mi.mesh.surface_get_material(i).resource_name
			if n == "lamp":
				mesh.surface_set_material(i, load("res://nature/pole.tres" if was == "LampPole" else "res://nature/glow.tres"))
			else:
				mesh.surface_set_material(i, mats[n.get_slice("_", 1) + str(was == "Leaf")])
		ResourceSaver.save(mesh, "res://nature/%s.res" % n, ResourceSaver.FLAG_COMPRESS)
	scene.free()
	print("MATERIALS ok ", DirAccess.get_files_at(M).size())
	quit()
