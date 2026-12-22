extends SceneTree
# cout.gd -- x z cap … : triangles et appels de dessin réels (image + ombres), pour chaque famille d'arbres donnée par --arbres
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.menu.close()
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 0.25
	for p in [[-397, 440, 180], [-21, -632, 90], [154, -1345, 0], [1740, -1800, 90]]:
		m._depart(Vector3(p[0], 0, p[1]), p[2]); for i in 5: await process_frame
		var us := Time.get_ticks_usec(); for i in 200: m.forest._pick(m.camera.position, Vector3.FORWARD)
		us = (Time.get_ticks_usec() - us) / 200
		var r := root.get_viewport_rid(); var o := []
		for ty in 2: o.append(RenderingServer.viewport_get_render_info(r, ty, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000); o.append(RenderingServer.viewport_get_render_info(r, ty, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		print("COUT %s : image %d k tri / %d appels, ombres %d k tri / %d appels, choix %d µs" % [p, o[0], o[1], o[2], o[3], us])
	quit()
