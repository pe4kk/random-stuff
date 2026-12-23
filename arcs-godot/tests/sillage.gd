extends SceneTree
# sillage.gd -- sortie : skieur en poudreuse vu de près, de face puis de dos
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.menu.close(); m.set_process(false); var s: Skier = m.skier; var c = m.core; var n: Vector3 = c.normal(330, 760)
	m._depart(Vector3(330, 0, 760), atan2(n.x, n.z)); s.vel = Vector3(n.x, 0, n.z).normalized() * 13.0; m._snap_view()
	for l in m.get_children():
		if l is CanvasLayer: l.visible = false
	root.scaling_3d_scale = 0.3; var k := 0
	for i in 200:
		var t := i / 30.0
		for q in 4:
			n = c.normal(s.pos.x, s.pos.z); var err := wrapf(s.yaw - atan2(n.x, n.z), -PI, PI)
			s.step(1.0 / 120.0, {"steer": clampf((err - 0.75 * signf(sin((t + q / 120.0) * TAU / 2.6))) * 1.6, -0.8, 0.8), "tuck": 0.0, "push": 0.0, "brake": 0.0, "jump": false})
		s.events.clear(); m._sync_view(1.0); m._update_body(1.0 / 30.0); m._update_camera(1.0 / 30.0, false); m._update_snow_fx(); m.terrain.update(m.camera.position)
		var bz: Vector3 = m.body.global_basis.z.normalized(); var bx: Vector3 = m.body.global_basis.x.normalized()
		if i in [80, 105]:
			root.scaling_3d_scale = 1.0
			m.camera.fov = 45.0; m.camera.look_at_from_position(m.v_pos + (bz * 2.6 + bx * 2.4 if k == 0 else -bz * 5.0 + bx * 1.6) + Vector3(0, 1.7, 0), m.v_pos + Vector3(0, 0.6, 0))
			await process_frame; await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [a[0], k]); k += 1; root.scaling_3d_scale = 0.3
		await process_frame
		if k == 2: break
	quit()
