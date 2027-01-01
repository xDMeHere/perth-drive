extends Node
## Where the time goes when a suburb tile is added.
func _ready() -> void:
	var s := Streamer.new()
	add_child(s)
	s.set_process(false)
	var tot := [0.0, 0.0, 0.0]
	var top := [0.0, 0.0, 0.0]
	var n := 0
	for x in range(3, 13, 2):
		for y in range(0, 18, 2):
			var p := s._path("n", Vector2i(x, y))
			if not ResourceLoader.exists(p):
				continue
			var scene: PackedScene = load(p)
			var a := Time.get_ticks_usec()
			var t: Node3D = scene.instantiate()
			var b := Time.get_ticks_usec()
			s._plant(t.get_meta("trees"), t, t.position, Vector2i(x, y))
			var c := Time.get_ticks_usec()
			add_child(t)
			var d := Time.get_ticks_usec()
			for i in 3:
				var v: float = [b - a, c - b, d - c][i] / 1000.0
				tot[i] += v
				top[i] = maxf(top[i], v)
			n += 1
			if n == 1:
				for k in t.get_children():
					print(k.name, " ", k.get_class(), " ", k.get_child_count())
			await get_tree().process_frame
			t.queue_free()
	print("TILE instantiate/trees/add  mean ", tot.map(func(v: float) -> float: return snappedf(v / n, 0.1)), " worst ", top.map(func(v: float) -> float: return snappedf(v, 0.1)))
	get_tree().quit()
