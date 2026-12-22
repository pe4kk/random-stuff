extends SceneTree
# chrono_img.gd -- préfixe piste : images du départ, du chrono en cours, de l'arrivée et du résultat ; « slalom » pour l'arrivée du slalom
var m; var o: String; var n := 0
func shot() -> void:
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [o, n]); n += 1
func put(p: PackedVector2Array, k: int, v: float) -> void:
	var d := (p[k + 1] - p[k]).normalized(); m.skier.place(p[k].x, p[k].y, atan2(d.x, d.y)); m.skier.vel = Vector3(d.x, 0, d.y) * v; m._snap_view(); m.tracks.reset()
func _initialize() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.menu.close(); m._restart(); var a := OS.get_cmdline_user_args(); o = a[0]; m._hint_t = 0.0
	if a[1] == "slalom":
		m._start_slalom(); await process_frame; m.slalom.state = "run"; m.slalom.save = false; m.slalom.time = 86.0; m.slalom.next = m.slalom.gates.size() - 1; var g: Dictionary = m.slalom.gates[-1]
		var q: Vector2 = g.c - g.d * 34.0; m.skier.place(q.x, q.y, atan2(g.d.x, g.d.y)); m.skier.vel = Vector3(g.d.x, 0, g.d.y) * 17.0; m.slalom._prev = q; m._snap_view()
		for i in 12: await process_frame
		await shot()
		for i in 60: await process_frame
		await shot(); print("SLALOM ", m.slalom.state, " menu ", m.menu.visible); quit(); return
	var c: Chrono = m.chrono; c.save = false; var nm := a[1].replace("_", " ")
	for l in c.lines:
		if l.name != nm: continue
		m._depart(Vector3(l.p[0].x, 0, l.p[0].y), 0.0); m._msg_t = 0.0; m.hud_msg.text = ""; put(l.p, l.s0 - 3, 9.0); c._prev = Vector2.INF
		for i in 8: await process_frame
		await shot()
		for i in 50: await process_frame
		await shot(); c.best[nm] = {"time": 71.4, "splits": []}; put(l.p, l.s1 - 7, 16.0); c.live[0].k = l.s1 - 8; c.live[0].time = 66.2
		for i in 14: await process_frame
		await shot()
		for i in 60: await process_frame
		await shot(); print("CHRONO ", c.shown, " menu ", m.menu.visible)
	quit()
