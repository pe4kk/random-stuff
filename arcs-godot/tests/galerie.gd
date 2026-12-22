extends SceneTree
# galerie.gd -- sortie x z nom,nom,... : arbres de près plantés dans le jeu, skieur à côté
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.menu.close(); m.set_process(false); var c = m.core; var x := float(a[1]); var z := float(a[2]); var kit := {}
	for l in m.get_children():
		if l is CanvasLayer: l.visible = false
	var g: Node3D = load("res://models/sapins.glb").instantiate()
	for n in g.find_children("*", "MeshInstance3D", true, false): kit[String(n.name)] = n.mesh
	var sun := Mood.sun_dir(int(m.menu.opts.mood)); var sd := Vector3(sun.x, 0, sun.z).normalized(); var back := (sd * 0.75 + Vector3(-sd.z, 0, sd.x) * 0.66).normalized(); var rt := Vector3(back.z, 0, -back.x)
	if x == 0.0 and z == 0.0:      # clairière douce, face à la vallée
		seed(int(a[4]) if a.size() > 4 else 1)
		for i in 60000:
			var q := Vector2(randf_range(-1500, 1500), randf_range(-1500, 1500)); var h0: float = c.height(q.x, q.y); var ok: bool = h0 > 1700.0 and c.normal(q.x, q.y).y > 0.965 and m.mask.piste(q.x, q.y) < 0.05 and m.forest.nearest(q.x, q.y, 14.0).i < 0 and m.forest.nearest(q.x, q.y, 45.0).i >= 0
			for e in [[-60.0, 6.0], [-200.0, 25.0], [-500.0, 70.0]]: ok = ok and c.inside(q.x + back.x * e[0], q.y + back.z * e[0], 50.0) and h0 - c.height(q.x + back.x * e[0], q.y + back.z * e[0]) > e[1]
			for e in [8.0, 16.0]: ok = ok and absf(c.height(q.x + back.x * e, q.y + back.z * e) - h0) < 2.2 and m.rocks.nearest(q.x + back.x * e, q.y + back.z * e, 9.0).i < 0
			if ok: x = q.x; z = q.y; print("GALERIE lieu ", q); break
	var names := a[3].split(","); var k := 0
	for nm in names:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = kit[nm]
		var spots := [[Vector3.ZERO, 14.0, 0.4]] if names.size() > 1 else [[Vector3.ZERO, 14.0, 0.4]]
		spots.append([-back * 9.0 + rt * 6.5, 10.0, 2.0]); spots.append([-back * 15.0 - rt * 6.0, 16.0, 4.0]); spots.append([-back * 24.0 + rt * 1.5, 13.0, 1.0]); mm.instance_count = spots.size()
		for i in spots.size():
			var p: Vector3 = Vector3(x, 0, z) + spots[i][0]; p.y = c.height(p.x, p.z) - 0.35; var h: float = spots[i][1]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, spots[i][2]).scaled(Vector3(h * 0.58, h, h * 0.58)), p)); mm.set_instance_custom_data(i, Color(1, 1, 1, 1))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = m.forest._mat; root.add_child(mi)
		var sp := Vector3(x, 0, z) + back * 3.0 - rt * 3.4; m.skier.place(sp.x, sp.z, atan2(-back.x, -back.z) + 0.5); m._sync_view(1.0); m._update_body(1.0)
		for v in 2:
			var eye := Vector3(x, c.height(x, z), z) + (back * 19.0 - rt * 1.0 + Vector3(0, 2.6, 0) if v == 0 else back * 5.2 + rt * 1.8 + Vector3(0, 2.0, 0)); eye.y = maxf(eye.y, c.height(eye.x, eye.z) + 1.0)
			m.camera.fov = 52.0; m.camera.position = eye; m.camera.look_at(Vector3(x, c.height(x, z) + (6.4 if v == 0 else 3.0), z) - rt * (1.0 if v == 0 else 0.6)); m.terrain.update(eye)
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s_%d.png" % [a[0], nm, v])
		mi.queue_free()
	print("GALERIE ok"); quit()
