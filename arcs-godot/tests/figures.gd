extends SceneTree
# une figure filmée : figures.gd -- numéro_tremplin km/h steer flip grab(0/1) sortie [images] ; ou sans image : figures.gd -- bilan
func _drive(s: Skier, k: Dictionary, st: float, fl: float, gr: bool, until: float) -> Dictionary:
	var fly := not s.grounded
	var on := fly and s.air_time > 0.10 and s.eta > until
	return {"steer": st if on else 0.0, "flip": fl if on else 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0,
		"jump": (gr and fly and s.air_time > 0.22 and s.eta > 0.35) if fly else Vector2(s.pos.x - k.x, s.pos.z - k.z).dot(Vector2(sin(k.yaw), cos(k.yaw))) < 0.2}
func _put(m, k: Dictionary, v: float) -> void:
	var f := Vector3(sin(k.yaw), 0, cos(k.yaw)); m.skier.place(k.x - f.x * 18.0, k.z - f.z * 18.0, k.yaw); m.skier.vel = f * v / 3.6; m.skier.events.clear(); m.skier.jump_info = {}
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier
	if a[0] == "bilan":
		for c in [[1.0, 0.0, false, "360"], [1.0, 0.0, true, "360 grab"], [0.0, -1.0, false, "backflip"], [0.0, 1.0, false, "frontflip"], [0.0, -1.0, true, "back grab"], [1.0, -1.0, false, "cork"], [0.0, 0.0, true, "grab"]]:
			for v in [50.0, 75.0]:
				for late in [0.35, -1.0, 9.0]:      # lâche à temps, touche tenue jusqu'au sol, partie trop tard
					var ok := 0; var why := {}; var names := {}; var n := 0
					for k in m._kicks:
						_put(m, k, v); n += 1; var flew := false
						for i in 600:
							s.step(1.0 / 120.0, _drive(s, k, c[0] * (1.0 if late < 5.0 or s.eta < 0.6 else 0.0), c[1] * (1.0 if late < 5.0 or s.eta < 0.6 else 0.0), c[2], late if late < 5.0 else -1.0))
							if not s.grounded: flew = true
							if s.events.has("crash"): why[s.crash_msg] = why.get(s.crash_msg, 0) + 1; break
							if flew and s.events.has("jumped"): ok += 1; var nm: String = s.jump_info.trick.name; names[nm] = names.get(nm, 0) + 1; break
							s.events.clear()
					print("FIGURE %-10s %d km/h %s : posées %d/%d, chutes %s, %s" % [c[3], v, {0.35: "lâche à temps", -1.0: "touche tenue ", 9.0: "trop tard    "}[late], ok, n, why, names])
		quit(); return
	var k: Dictionary = m._kicks[int(a[0])]; _put(m, k, float(a[1])); m._sync_view(1.0); m._update_body(1.0); m._update_camera(1.0, true); if OS.has_environment("VUE"): m.cam_mode = int(OS.get_environment("VUE"))
	m.hud.visible = false; m.hud_msg.visible = false
	for l in m.get_children():
		if l is CanvasLayer: l.visible = false
	var N := int(a[6]) if a.size() > 6 else 8; var fi := 0; var tot := 0.0; var post := 0.0
	for i in 900:
		var fly0 := not s.grounded
		if OS.has_environment("GRAB") and s.grabs.is_empty() and s.grab <= 0.02: s._grab_n = int(OS.get_environment("GRAB"))
		for q in 2:
			s.step(1.0 / 120.0, _drive(s, k, float(a[2]), float(a[3]), int(a[4]) > 0, 0.35))
			if s.events.has("jumped"): print("FIGURE ", s.jump_info)
			if s.events.has("crash"): print("FIGURE chute ", s.crash_msg)
			s.events.clear()
		var act := 0.0 if s.grounded else clampf(maxf(absf(s.spin_v) / 5.0, maxf(1.0 if s.flip_way != 0 else 0.0, s.grab)), 0.0, 1.0)
		m._show = move_toward(m._show, act, 1.0 / 15.0); m._sync_view(1.0); m._update_body(1.0 / 60.0); m._update_camera(1.0 / 60.0, false); m._update_snow_fx()
		if not s.grounded and tot == 0.0: tot = s.eta
		if tot > 0.0 and s.grounded and s.air_time > 0.4: post += 1.0 / 60.0
		if tot > 0.0 and (not s.grounded and s.air_time >= tot * (fi + 0.3) / (N - 1.0) or post > 0.12) and fi < N:
			m.terrain.update(m.camera.position); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s_%d.png" % [a[5], fi]); fi += 1
			if post > 0.12: break
	quit()
