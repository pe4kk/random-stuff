extends SceneTree
# « --nature » : les sauts naturels hors-piste
# chaque tremplin à 40, 60, 80 km/h, droit puis en tournant, avec et sans Espace : sauts, chutes
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); var s: Skier = m.skier
	var kicks: Array = m._kicks if not m.args.has("nature") else JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json")).filter(func(k): return k.lieu != "vagues")
	for c in [[40, 0.0, false], [60, 0.0, false], [80, 0.0, false], [60, 0.5, false], [60, 1.0, false], [70, 0.5, true], [70, 1.0, true]]:
		var n := 0; var falls := 0; var why := {}; var d := []
		for k in kicks:
			var f := Vector3(sin(k.yaw), 0, cos(k.yaw)); s.place(k.x - f.x * 18.0, k.z - f.z * 18.0, k.yaw); s.vel = f * c[0] / 3.6; s.events.clear(); n += 1; var p0 := Vector3.INF
			for i in 420:
				var fly := not s.grounded
				s.step(1.0 / 120.0, {"steer": c[1] if fly else 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": c[2] and i < 200 and s.grounded and Vector2(s.pos.x - k.x, s.pos.z - k.z).length() > 2.0})
				if fly and p0 == Vector3.INF: p0 = s.pos
				if s.events.has("crash"): falls += 1; why[s.crash_msg] = why.get(s.crash_msg, 0) + 1; break
				if p0 != Vector3.INF and s.grounded and s.pos.distance_to(p0) > 4.0: d.append(s.pos.distance_to(p0)); break
				s.events.clear()
		d.sort(); print("TREMPLIN %d km/h virage %.1f Espace %s : %d/%d sauts, médian %.0f m, chutes %d %s" % [c[0], c[1], c[2], d.size(), n, d[d.size() / 2] if d.size() else 0.0, falls, why])
	quit()
