extends SceneTree
# clics.gd : 600 départs au hasard sur la carte (bords compris) : place trouvée, à quelle distance, et les 2,5 premières secondes sans rien toucher
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier; seed(7); var ds := []; var falls := {}; var still := 0; var none := 0; var slow := 0; var tmax := 0; var ex := []
	for i in 600:
		var w := Vector2(randf_range(-2048, 6144), randf_range(-2048, 6144)); if i < 60: w = Vector2(randf_range(-700, 100), randf_range(-1100, -200))      # village
		m.hud_msg.text = ""; m.run = {"on": false}; var t := Time.get_ticks_usec(); m._spawn_at(w); tmax = maxi(tmax, Time.get_ticks_usec() - t)
		if m.hud_msg.text.begins_with("Pas"): none += 1; ex.append("aucune place %s" % w.round()); continue
		var p := Vector2(s.pos.x, s.pos.z); ds.append(p.distance_to(w.clamp(Vector2(-1977, -1977), Vector2(6073, 6073)))); s.events.clear(); var hit := false
		for k in 300:
			s.step(1.0 / 120.0, {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false})
			if s.events.has("crash"): falls[s.crash_msg] = falls.get(s.crash_msg, 0) + 1; ex.append("%s %s en %.1f s" % [s.crash_msg, p.round(), k / 120.0]); s.events.clear(); hit = true; break
			s.events.clear()
		if not hit and Vector2(s.pos.x, s.pos.z).distance_to(p) < 5.0: still += 1; ex.append("immobile %s pente %d°" % [p.round(), rad_to_deg(acos(m.core.normal(p.x, p.y, 6.0).y))])
	ds.sort(); print("CLICS %d départs, sans place %d ; écart au clic médian %.1f m, 95 %% %.1f, max %.1f ; chutes en 2,5 s %s ; immobiles %d ; calcul max %d ms" % [ds.size(), none, ds[ds.size() / 2], ds[int(ds.size() * 0.95)], ds[-1], falls, still, tmax / 1000])
	for e in ex.slice(0, 25): print("  ", e)
	quit()
