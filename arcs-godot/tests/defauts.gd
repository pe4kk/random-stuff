extends SceneTree
# defauts.gd : défauts déjà corrigés, à ne pas voir revenir (tape sur ↓ en l'air, creux, bord du domaine, schuss, aide au départ)
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	var s: Skier = m.skier; m._menu("free"); await process_frame; await process_frame; print("DEFAUT aide visible au premier départ : ", m._hint_t > 5.0); m.set_process(false); m.menu.close()
	const Z := {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false, "flip": 0.0}
	for hold in [0.09, 0.12, 0.16, 0.20, 0.3, 0.5]:
		var bad := 0; var n := 0
		for k in [6, 14, 22, 30, 38, 46, 54]:
			var l: Dictionary = {}
			for c in m.chrono.lines: if c.name == "Cachette": l = c
			var p: PackedVector2Array = l.p; var d := p[k + 1] - p[k]; m._depart(Vector3(p[k].x, 0, p[k].y), atan2(d.x, d.y)); s.vel = s.vel.normalized() * 15.0; s.events.clear(); var air := -1.0; var i := Z.duplicate()
			for f in 480:
				i.jump = f > 10 and f < 60; if not s.grounded: air = maxf(air, 0.0) + 1.0 / 120.0
				i.flip = -1.0 if air > 0.06 and air < 0.06 + hold else 0.0; s.step(1.0 / 120.0, i)
				if s.crash_t > 0.0: bad += 1; break
			n += 1
		print("DEFAUT tape ↓ %.2f s : %d chutes / %d" % [hold, bad, n])
	for q in [Vector2(260, 1345), Vector2(645, -184), Vector2(340, 370)]:
		var out := 0
		for a in 16:
			s.place(q.x, q.y, a * TAU / 16.0); s.vel = Vector3.ZERO; s.events.clear(); var i := Z.duplicate(); i.push = 1.0; i.tuck = 1.0
			for f in 120 * 25:
				s.step(1.0 / 120.0, i)
				if Vector2(s.pos.x, s.pos.z).distance_to(q) > 45.0: out += 1; break
		print("DEFAUT creux %s : sort %d / 16 en poussant tout droit" % [q, out])
	for nm in ["Cachette", "Mont-Blanc", "Belvédère", "Arpette"]:
		for l in m.chrono.lines:
			if l.name != nm: continue
			for ease in [false, true]:                      # touche ↑ tenue tout du long, ou relevée dans les virages
				var p: PackedVector2Array = l.p; var k: int = maxi(0, l.s0 - 3); var d := p[k + 1] - p[k]; m._depart(Vector3(p[k].x, 0, p[k].y), atan2(d.x, d.y)); s.events.clear(); var t := 0.0; var falls := 0; var off := 0.0; var vx := 0.0; var was := false
				while t < 200.0 and k < p.size() - 4:
					var at := Vector2(s.pos.x, s.pos.z)
					for j in range(k, mini(k + 12, p.size() - 1)): if p[j].distance_squared_to(at) < p[k].distance_squared_to(at): k = j
					var to := p[mini(k + 3 + int(s.speed() / 6.0), p.size() - 1)] - at; var e := wrapf(atan2(to.x, to.y) - s.yaw, -PI, PI)
					var i := Z.duplicate(); i.steer = clampf(-e * 2.6, -1.0, 1.0); i.push = 1.0; i.tuck = 1.0 if not ease or absf(e) < 0.12 else 0.0
					for f in 2: s.step(1.0 / 120.0, i); t += 1.0 / 120.0
					if s.crash_t > 0.0 and not was: falls += 1
					was = s.crash_t > 0.0; vx = maxf(vx, s.speed() * 3.6); if p[k].distance_to(at) > 14.0: off += 1.0 / 60.0
				print("DEFAUT schuss %s %s : %.1f s, max %d km/h, %d chutes, %.1f s hors du tracé" % [nm, "relevé en virage" if ease else "tenu", t, vx, falls, off])
	s.place(-1900.0, 300.0, -PI / 2.0); m._edge_t = 1.79; s.pos.x = -(m.core.half - Skier.EDGE) + 0.5; var before := Vector2(s.pos.x, s.pos.z); m._edge(0.05); m._edge(0.05)
	print("DEFAUT bord : replacé à %d m" % before.distance_to(Vector2(s.pos.x, s.pos.z)))
	quit()
