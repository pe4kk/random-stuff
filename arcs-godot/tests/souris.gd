extends SceneTree
# souris.gd -- préfixe : vraie souris sur le plan (survol, clic, zoom + clic, glisser), images du plan et de l'arrivée
var m
func ev(p: Vector2, b := 0, down := false) -> void:
	var e: InputEventMouse
	if b == 0: e = InputEventMouseMotion.new(); (e as InputEventMouseMotion).button_mask = 1 if down else 0
	else: e = InputEventMouseButton.new(); e.button_index = b; e.pressed = down
	e.position = p; e.global_position = p; root.push_input(e, true); await process_frame
func _initialize() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.menu.close(); var o: String = OS.get_cmdline_user_args()[0]; var n := 0
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; var sz: Vector2 = m.map_view.size
	for c in [Vector2(0.30, 0.62), Vector2(0.72, 0.80), Vector2(0.52, 0.45)]:
		m._toggle_map(true); await process_frame; var p: Vector2 = sz * c
		if n == 1: await ev(p, 4, true); await ev(p, 4, true)
		if n == 2: await ev(p, 1, true); await ev(p + Vector2(60, 40), 0, true); await ev(p + Vector2(60, 40), 1, false); print("SOURIS glisser : carte encore ouverte ", m.map_view.visible)
		await ev(p); var w: Vector2 = m.map_view.screen_to_world(p); var t: String = m._map_info(w)
		await process_frame; await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [o, n * 2])
		await ev(p, 1, true); await ev(p, 1, false)
		print("SOURIS clic %s « %s » -> skieur à %.1f m, carte fermée %s, « %s »" % [w.round(), t, w.distance_to(Vector2(m.skier.pos.x, m.skier.pos.z)), not m.map_view.visible, m.hud_msg.text])
		for i in 14: await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [o, n * 2 + 1]); n += 1
	quit()
