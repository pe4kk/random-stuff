extends SceneTree
# descente droite dans les bosses, chaque piste : vitesse, chutes, vols
func _initialize() -> void:
	var t0 := Time.get_ticks_msec(); var hf := HeightField.new("res://data/core_low_%d.f32", 4096, 4096.0, Vector2(2048, 2048)); t0 = Time.get_ticks_msec(); hf.add_bumps("res://data/moguls.bin"); print("MOG chargement %d ms" % (Time.get_ticks_msec() - t0))
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); var s: Skier = m.skier
	for on in [true]:
		if not on: m.core._bn = 0
		for nm in ["225831772", "241935033", "819154052", "682829747", "50118203", "367871542", "822124228", "710263084"]:
			for vm in [35, 50, 65, 130]:
				var p = null
				for q in m.features.pistes:
					if q.id == nm: p = q
				var pts: Array = p.pts.duplicate(); if m.core.height(pts[0][0], pts[0][1]) < m.core.height(pts[-1][0], pts[-1][1]): pts.reverse()
				m._route.clear(); m._route_i = 0
				for q in pts:
					if m.core.inside(q[0], q[1], 75.0): m._route.append(Vector2(q[0], q[1]))
				var a: Vector2 = m._route[0]; var b: Vector2 = m._route[1]; s.place(a.x, a.y, atan2(b.x - a.x, b.y - a.y)); m.args["vmax"] = str(vm)
				var t := 0.0; var falls := 0; var fly := 0; var gap := 0.0; var vs := 0.0; var vx := 0.0; var n := 0; var wob := 0; var air := 0.0; var amax := 0.0; var msg := ""
				while t < 150.0 and Vector2(s.pos.x, s.pos.z).distance_to(m._route[-1]) > 20.0:
					s.step(1.0 / 120.0, m._pilot()); t += 1.0 / 120.0
					for ev in s.events:
						if ev == "crash": falls += 1; msg += s.crash_msg + " "
						if ev == "stagger": wob += 1
					s.events.clear()
					if s.mogul > 0.3: vs += s.speed(); n += 1; vx = maxf(vx, s.speed())
					if not s.grounded: air += 1.0 / 120.0; amax = maxf(amax, s.air_time)
				print("MOG %s %-14s vise %3d : %5.1f s, moyenne %2.0f km/h, max %2.0f, chutes %d %s, vacille %d, en l'air %.1f s (plus long %.2f)" % ["bosses" if on else "lisse ", p.name, vm, t, vs / maxi(1, n) * 3.6, vx * 3.6, falls, msg, wob, air, amax])
	quit()
