extends SceneTree
# une image de jeu par point de SP (x z cap), dans OUTF_n.png
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.menu.close(); m._first_run = false; m._hint_t = 0.0; var k := 0
	for l in FileAccess.get_file_as_string(OS.get_environment("SP")).strip_edges().split("\n"):
		var a := l.split(" "); var y := float(a[2]); m._depart(Vector3(float(a[0]), 0, float(a[1])), y); m.skier.vel = Vector3(sin(y), 0, cos(y)) * 9.0
		for i in int(OS.get_environment("IMG") if OS.has_environment("IMG") else "22"): await process_frame
		root.get_texture().get_image().save_png("%s_%d.png" % [OS.get_environment("OUTF"), k]); k += 1
	quit()
