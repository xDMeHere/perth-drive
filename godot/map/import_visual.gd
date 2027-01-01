@tool
extends EditorScenePostImport
## Draw distances and shadow settings for the visible city chunks.

func _post_import(scene: Node) -> Object:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("Terrain") or n.begins_with("Roads"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif n.begins_with("Trees"):
			mi.visibility_range_end = 1400.0
		elif n.begins_with("Props"):
			mi.visibility_range_end = 900.0
	return scene
