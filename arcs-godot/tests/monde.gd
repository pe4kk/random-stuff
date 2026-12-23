extends SceneTree
# monde.gd : chaque lieu et chaque étoile se laisse-t-il trouver ? Un robot part un peu plus haut et vise dessus (rien n'est enregistré)
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.set_process(false); m.menu.close(); var w: Monde = m.monde; w.save = false; w.found.clear(); w.taken.clear(); var s: Skier = m.skier; var falls := {}; var miss := []; var ms := []
	var arg := OS.get_cmdline_user_args(); var part := int(arg[0].get_slice("/", 0)) if arg.size() > 0 else 0; var by := int(arg[0].get_slice("/", 1)) if arg.size() > 0 else 1      # « 0/2 » : une part du travail
	var pl := range(w.places.size()).filter(func(i): return i % by == part).map(func(i): return w.places[i]); var st_ := range(w.stars.size()).filter(func(i): return i % by == part).map(func(i): return w.stars[i])
	for l in pl:
		var n := w.hf.normal(l.x, l.z, 12.0); var up := -Vector2(n.x, n.z).normalized(); var r: float = Monde.REACH[l.k]; var ok := false
		for a in [0.0, 0.6, -0.6, 1.3, -1.3]:
			var p := Vector2(l.x, l.z) + up.rotated(a) * (r + 14.0); if not m.core.inside(p.x, p.y, 70.0): continue
			var d := Vector2(l.x, l.z) - p; s.place(p.x, p.y, atan2(d.x, d.y)); s.vel = Vector3(d.x, 0, d.y).normalized() * 8.0; s.events.clear()
			for i in 60 * 12:
				var q := Vector2(l.x - s.pos.x, l.z - s.pos.z); var e := wrapf(s.yaw - atan2(q.x, q.y), -PI, PI)
				for h in 2: s.step(1.0 / 120.0, {"steer": clampf(e * 2.4, -1, 1), "tuck": 0.0, "push": 1.0 if s.speed() < 5.0 else 0.0, "brake": 0.0, "jump": false})
				s.events.clear(); w.step(1.0 / 60.0, s.pos)
				if w.found.has(l.n): ok = true; break
			if ok: break
		if not ok: miss.append("%s (%d,%d)" % [l.n, l.x, l.z])
	print("MONDE lieux %d / %d trouvés ; manqués %s" % [pl.size() - miss.size(), pl.size(), miss])
	var jumps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json")); var bad := []
	for st in st_:
		var o: Vector3 = st[0]; var ok := false; var n := w.hf.normal(o.x, o.z, 12.0); var dn := Vector2(n.x, n.z).normalized(); var jump := false
		for k in jumps: if Vector2(k.x, k.z).distance_to(Vector2(o.x, o.z)) < 7.5: dn = Vector2(sin(k.yaw), cos(k.yaw)); jump = true; break
		for v in [12.0, 17.0, 8.0]:
			for a in [0.0, 0.35, -0.35]:
				var p := Vector2(o.x, o.z) - dn.rotated(a) * 26.0; if not m.core.inside(p.x, p.y, 65.0): continue
				var d := Vector2(o.x, o.z) - p; s.place(p.x, p.y, atan2(d.x, d.y)); s.vel = Vector3(d.x, 0, d.y).normalized() * v; s.events.clear()
				for i in 60 * 5:
					var q := Vector2(o.x - s.pos.x, o.z - s.pos.z); var e := wrapf(s.yaw - atan2(q.x, q.y), -PI, PI)
					for h in 2: s.step(1.0 / 120.0, {"steer": clampf(e * 2.4, -1, 1) if s.grounded else 0.0, "tuck": 0.0, "push": 1.0 if s.speed() < 5.0 else 0.0, "brake": 0.0, "jump": false})
					if s.events.has("crash"): falls[s.crash_msg] = falls.get(s.crash_msg, 0) + 1; s.events.clear(); break
					s.events.clear(); var u := Time.get_ticks_usec(); w.step(1.0 / 60.0, s.pos); ms.append(Time.get_ticks_usec() - u)
					if w.taken.has(st[2]): ok = true; break
					if q.dot(d) < -10.0: break
				if ok: break
			if ok: break
		if not ok: bad.append("%s%s" % [st[2], " saut" if jump else ""])
	ms.sort(); print("MONDE étoiles %d / %d prises ; manquées %s ; chutes en route %s ; calcul médian %d µs, 99 %% %d µs" % [st_.size() - bad.size(), st_.size(), bad, falls, ms[ms.size() / 2], ms[int(ms.size() * 0.99)]]); quit()
