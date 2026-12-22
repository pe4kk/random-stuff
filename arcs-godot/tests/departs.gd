extends SceneTree
# chaque départ de la carte : libre, sur une piste, et ça descend tout seul ; puis toutes les pistes : sapins près de l'axe
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier; var bad := 0
	for i in m.lifts.size():
		if m.lifts[i].has("line"): continue      # départs en forêt : il faut tourner, voir couloirs.gd
		m._spawn_at_lift(i); s.events.clear(); var p0 := s.pos; var v0 := s.speed(); var falls := 0; var ps: Array = m._piste_at(p0.x, p0.z)
		for k in 1200:
			s.step(1.0 / 120.0, {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false})
			if k == 479 or s.events.has("crash"): if s.events.has("crash"): falls += 1; break
			s.events.clear()
			if k == 600: break
		var d := Vector2(s.pos.x - p0.x, s.pos.z - p0.z).length(); if d < 25.0: bad += 1
		print("DEPART %-22s (%d, %d) sur %s : %d km/h au départ, %d m en 5 s, chute %d%s" % [m.lifts[i].name, p0.x, p0.z, str(ps[2]) if ps.size() > 0 else "-", v0 * 3.6, d, falls, "   <-- FAIBLE" if d < 25.0 else ""])
	var near := 0; var out := 0; var n := 0
	for p in m.features.pistes:
		if p.get("area", false): continue
		for k in p.pts.size() - 1:
			var a := Vector2(p.pts[k][0], p.pts[k][1]); var b := Vector2(p.pts[k + 1][0], p.pts[k + 1][1])
			for t in int(a.distance_to(b) / 5.0) + 1:
				var c := a.lerp(b, t * 5.0 / maxf(5.0, a.distance_to(b)))
				if not m.core.inside(c.x, c.y, 60.0): continue
				n += 1
				if m.forest.nearest(c.x, c.y, 4.0).d < 3.0: near += 1
				if m.mask.piste(c.x, c.y) < 0.3: out += 1
	print("AXES %d points : sapin à moins de 3 m %d, hors damage %d" % [n, near, out]); print("DEPARTS faibles : ", bad); quit()
