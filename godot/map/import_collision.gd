@tool
extends EditorScenePostImport
## Turns every mesh in perth_collision.glb into an invisible static collider.
## Layer 1: terrain and roads. Layer 2: buildings, tree trunks and the edge of the world.

func _post_import(scene: Node) -> Object:
	scene.name = "PerthCollision"
	var meshes: Array[Node] = []
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n is Node3D:
			xf = n.transform * xf
			n = n.get_parent()
		var faces := mi.mesh.get_faces()
		for i in faces.size():
			faces[i] = xf * faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		body.name = String(mi.name).trim_prefix("COL_")
		var ground := "Terrain" in mi.name or "Roads" in mi.name
		body.collision_layer = 1 if ground else 2
		body.collision_mask = 0
		scene.add_child(body, true)
		body.owner = scene
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		cs.shape = shape
		body.add_child(cs)
		cs.owner = scene
		meshes.append(mi)
	for m in meshes:
		m.get_parent().remove_child(m)
		m.free()
	return scene
