extends SceneTree
# poudreuse : 160 départs hors-piste dans la pente, vitesse atteinte selon la conduite (sans arbres ni rochers)
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier; var c = m.core; var pts := []; seed(4)
	while pts.size() < 160:
		var x := randf_range(-1700, 1700); var z := randf_range(-1700, 1700); var n: Vector3 = c.normal(x, z); var a := rad_to_deg(acos(n.y))
		if a < 8.0 or a > 42.0 or c.bumpy(x, z) > 0.0: continue
		var d := Vector2(n.x, n.z).normalized(); var ok := true
		for q in [0, 40, 80, 120, 160]:
			if m.mask.piste(x + d.x * q, z + d.y * q) > 0.1: ok = false
		if ok: pts.append([x, z, atan2(d.x, d.y), rad_to_deg(atan((c.height(x, z) - c.height(x + d.x * 100, z + d.y * 100)) / 100.0))])
	s.forest.xs.fill(1e6); s.rocks = null
	for mode in ["droit", "schuss", "virages", "freins"]:
		var bin := {}
		for p in pts:
			s.place(p[0], p[1], p[2]); s.events.clear(); s.vel = Vector3(sin(p[2]), 0, cos(p[2])) * 3.0; var v := 0.0; var k := 0; var low := 0
			for i in 1200:
				var t := i / 120.0; var n: Vector3 = c.normal(s.pos.x, s.pos.z); var err := wrapf(s.yaw - atan2(n.x, n.z), -PI, PI)
				var st := clampf(err * 1.5, -1, 1) if mode != "virages" else clampf((err - 0.75 * signf(sin(t * TAU / 2.8))) * 1.6, -0.75, 0.75)
				s.step(1.0 / 120.0, {"steer": st, "tuck": 1.0 if mode == "schuss" else 0.0, "push": 0.0, "brake": 0.5 if mode == "freins" else 0.0, "jump": false})
				if s.events.has("crash"): break
				s.events.clear()
				if i > 480: v += s.speed() * 3.6; k += 1
			var b := clampi(int(p[3] / 8.0), 0, 4)
			if k > 0:
				if not bin.has(b): bin[b] = []
				bin[b].append(v / k)
		var t := ""
		for b in 5:
			if bin.has(b):
				var q: Array = bin[b]; q.sort(); t += "  %d-%d° %d km/h (min %d)" % [b * 8, b * 8 + 8, q[q.size() / 2], q[0]]
		print("POUDRE %-8s" % mode, t)
	quit()
