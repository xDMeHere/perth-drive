extends SceneTree
## Join codes: every address survives the trip, and most typing mistakes are caught.
func _init() -> void:
	var bad := 0
	var caught := 0
	for i in 20000:
		var a := "%d.%d.%d.%d" % [randi() % 256, randi() % 256, randi() % 256, randi() % 256]
		var port := 1024 + randi() % 64000
		var c := Net.code_for(a, port)
		bad += int(Net.read_address(c.to_lower()) != [a, port])
		var k := randi() % 5
		var typo := c.left(k) + Net.CODE[(Net.CODE.find(c[k]) + 1 + randi() % 31) % 32] + c.substr(k + 1)
		caught += int(Net.read_address(typo).is_empty())
	print("CODES wrong ", bad, " typing mistakes caught % ", caught / 200.0, " ", Net.code_for("127.0.0.1", 24560))
	for t in ["example.org", "1.2.3.4:5000", "1.2.3.4", "", "a b", "x:99999", "my-server.net:24560"]:
		print("  ", t, " -> ", Net.read_address(t))
	quit()
