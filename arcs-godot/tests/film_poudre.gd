extends SceneTree
# film_poudre.gd -- x z sortie [images] [secondes avant] : virages enchaînés en poudreuse
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.menu.close(); m.set_process(false); var s: Skier = m.skier; var c = m.core; var x := float(a[0]); var z := float(a[1]); var n: Vector3 = c.normal(x, z)
	m._depart(Vector3(x, 0, z), atan2(n.x, n.z)); s.vel = Vector3(n.x, 0, n.z).normalized() * 13.0; m._snap_view(); m.hud_msg.visible = false
	for l in m.get_children():
		if l is CanvasLayer: l.visible = false
	var N := int(a[3]) if a.size() > 3 else 4; var fi := 0; var t0 := float(a[4]) if a.size() > 4 else 1.6
	root.scaling_3d_scale = 0.3
	for i in 400:
		var t := i / 30.0
		for q in 4:
			n = c.normal(s.pos.x, s.pos.z); var err := wrapf(s.yaw - atan2(n.x, n.z), -PI, PI)
			s.step(1.0 / 120.0, {"steer": clampf((err - 0.75 * signf(sin((t + q / 120.0) * TAU / 2.6))) * 1.6, -0.8, 0.8), "tuck": 0.0, "push": 0.0, "brake": 0.0, "jump": false})
		s.events.clear(); m._sync_view(1.0); m._update_body(1.0 / 30.0); m._update_camera(1.0 / 30.0, false); m._update_snow_fx(); m.terrain.update(m.camera.position); await process_frame
		if t > t0 + fi * 0.65:
			root.scaling_3d_scale = 1.0; await process_frame; await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [a[2], fi]); fi += 1; root.scaling_3d_scale = 0.3
			if fi >= N: break
	print("FILM vitesse %d km/h, %s" % [s.speed() * 3.6, s.crash_msg]); quit()
