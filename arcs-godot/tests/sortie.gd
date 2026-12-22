extends SceneTree
# sortir de la piste : cap à 45° vers chaque bord, sans rien toucher, 5 s
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); var s: Skier = m.skier
	for nm in ["Belvédère", "Mont-Blanc", "Cachette", "Arpette", "Rouelles", "Secret"]:
		for kmh in [30, 50, 75]:
			var n := 0; var why := {}; var wob := 0; var amax := 0.0; var fl := 0; var tot := {"-1": [0, 0], "1": [0, 0]}
			for q in m.features.pistes:
				if q.name != nm or q.get("area", false): continue
				for i in range(1, q.pts.size() - 1, 2):
					var a := Vector2(q.pts[i][0], q.pts[i][1]); if not m.core.inside(a.x, a.y, 150.0): continue
					var d := Vector2(q.pts[i + 1][0] - a.x, q.pts[i + 1][1] - a.y).normalized(); if m.core.height(a.x + d.x * 10, a.y + d.y * 10) > m.core.height(a.x, a.y): d = -d
					for sd in [-1.0, 1.0]:
						var dir := d.rotated(sd * PI / 4); s.place(a.x, a.y, atan2(dir.x, dir.y)); s.vel = Vector3(dir.x, 0, dir.y) * kmh / 3.6; n += 1; s.events.clear()
						for k in 600:
							s.step(1.0 / 120.0, {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false}); if not s.grounded: amax = maxf(amax, s.air_time)
							if s.events.has("stagger"): wob += 1
							if s.events.has("crash"): fl += 1; why[s.crash_msg] = why.get(s.crash_msg, 0) + 1; break
							s.events.clear()
			print("SORTIE %-10s %d km/h : %d essais, chutes %d %s, vacille %d, plus long vol %.1f s" % [nm, kmh, n, fl, why, wob, amax])
	quit()
