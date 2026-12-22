extends SceneTree
# couloirs en forêt : un robot suit chaque tracé à trois vitesses ; « avant » rejoue la même ligne avec les arbres d'origine
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier
	for old in ([false] if m.args.has("detail") else [false, true]):
		if old:
			var f = Forest.new("res://data/trees.f32", m.core, m.mask); s.forest = f
		for vise in [35.0, 50.0, 65.0]:
			var falls := 0; var br := 0; var done := 0; var vs := 0.0; var n := 0; var why := {}; var bad := []
			for li in m.lifts.size():
				if not m.lifts[li].has("line"): continue
				var L: PackedVector2Array = m.lifts[li].line; s.place(L[0].x, L[0].y, m.lifts[li].yaw); s.events.clear(); s.vel = Vector3(sin(s.yaw), 0, cos(s.yaw)) * 5.0; var k := 0; var fell := 0
				for i in 120 * 90:
					var p := Vector2(s.pos.x, s.pos.z)
					while k < L.size() - 1 and p.distance_to(L[k]) < maxf(7.0, s.speed() * 0.75): k += 1
					if k >= L.size() - 1 and p.distance_to(L[-1]) < 12.0: done += 1; break
					var d := L[k] - p; var e := wrapf(s.yaw - atan2(d.x, d.y), -PI, PI)
					s.step(1.0 / 120.0, {"steer": clampf(e * 2.4, -1, 1), "tuck": 0.0, "push": 1.0 if s.speed() < 4.0 else 0.0, "brake": clampf((s.speed() * 3.6 - vise) / 12.0, 0, 1), "jump": false})
					if s.events.has("branch"): br += 1
					if s.events.has("crash"):
						if m.args.has("detail"): print("  chute ", m.lifts[li].name, " ", s.pos.round(), " vise ", vise, " sapin à ", snappedf(s.forest.nearest(s.pos.x, s.pos.z, 9.0).d, 0.1), " rocher ", s.rocks.nearest(s.pos.x, s.pos.z, 9.0))
						fell += 1; why[s.crash_why if "crash_why" in s else "?"] = 1; s.events.clear(); s.place(L[k].x, L[k].y, atan2(d.x, d.y)); s.events.clear(); s.vel = Vector3(d.x, 0, d.y).normalized() * 5.0
						if fell > 8: break
					s.events.clear(); vs += s.speed() * 3.6; n += 1
				if k < L.size() - 1 or Vector2(s.pos.x, s.pos.z).distance_to(L[-1]) >= 12.0: bad.append("%s s'arrête à %d/%d %d km/h (%d,%d)" % [m.lifts[li].name, k, L.size(), s.speed() * 3.6, s.pos.x, s.pos.z])
				falls += fell; if fell > 0: bad.append("%s:%d" % [m.lifts[li].name, fell])
			print("COULOIRS %s vise %d : %d/16 au bout, %d chutes, %d branches frôlées, moyenne %d km/h  %s" % ["avant" if old else "après", vise, done, falls, br, vs / n, " ".join(bad)])
	quit()
