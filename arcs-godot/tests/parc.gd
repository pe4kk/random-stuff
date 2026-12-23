extends SceneTree
# snowpark : tables à trois vitesses (droit, avec 360, avec salto), rails et box (droit, décalé, en travers, saut au milieu, contre le flanc), passages complets, obstacles oubliés
var m; var s: Skier; var P: Parc
func _initialize() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.set_process(false); s = m.skier; P = m.parc
	var n := 0
	for k in m.station.pylons: for q in m.station.pylons[k]: if P.where(q).x >= 0.0 and P.where(q).x > 20.0 and absf(P.where(q).y) != 0.0 and not P.poses.has(q): n += 1; print("  pylône dans le parc : s %.0f v %.0f" % [P.where(q).x, P.where(q).y])
	for i in 700: for v in range(-36, 37, 6): var q := P.at(float(i) + 25.0, v); if absf(v) < P.demi[clampi(int((i + 25.0) / 4.0), 0, P.demi.size() - 1)] and P.where(Vector2(q.x, q.z)).x > 0.0 and (m.forest.nearest(q.x, q.z, 1.5).i >= 0 or _rock(q) or not m.station.hit(Vector2(q.x, q.z), 0.5, q.y + 1.0).is_empty()): n += 1; print("  obstacle à s %d v %d" % [i + 25, v])
	for t in m.crowd.paths: for q in t.pts: if P.where(q).x > 60.0 and P.where(q).x < 690.0: n += 1; print("  la piste %s passe dans le parc, s %.0f v %.0f" % [t.name, P.where(q).x, P.where(q).y]); break
	print("PARC obstacles : %d" % n)
	for e in P.mods: if e.kind == "table": _table(e)
	for r in P.rails: _rail(r)
	for l in [["bleue", 25.0, 0.0], ["rouge", 1.0, 0.0], ["noire", -24.0, 1.0]]: _run(l)
	quit()

func _rock(q: Vector3) -> bool: var k: Dictionary = m.rocks.nearest(q.x, q.z, 1.5); return k.i >= 0 and k.d - k.rad < 1.0
func _inp(o := {}) -> Dictionary: return {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false, "flip": 0.0}.merged(o, true)
func _go(e, back: float, v: float, kmh: float) -> void:
	var q: Vector2 = e.o - e.f * back + e.w * v; s.place(q.x, q.y, e.yaw); s.vel = Vector3(e.f.x, 0, e.f.y) * kmh / 3.6; s.events.clear(); s.safe = 0.0

func _table(e) -> void:
	var out := []
	for c in [["droit", 0.85], ["droit", 1.0], ["droit", 1.12], ["Espace", 1.0], ["360", 1.0], ["salto", 1.0], ["bord", 1.0]]:
		var want: float = {"bleue": 44.0, "rouge": 58.0, "noire": 65.0}[e.ligne] * c[1]
		_go(e, 14.0, e.wk - 0.5 if c[0] == "bord" else 0.0, want); var fly := false; var t := 0.0; var imp := 0.0; var res := "?"; var lip := 0.0
		for i in 1000:
			var u: float = (Vector2(s.pos.x, s.pos.z) - e.o).dot(e.f); var air := not s.grounded; var pre: Vector3 = s.vel
			s.step(1.0 / 120.0, _inp({"jump": c[0] in ["Espace", "360", "salto"] and u > -5.0 and s.grounded and not fly, "steer": 1.0 if c[0] == "360" and air and absf(s.spin) < 4.6 else 0.0, "flip": 1.0 if c[0] == "salto" and air and s.air_time > 0.06 and s._flips == 0.0 else 0.0}))
			if s.events.has("crash"): res = "CHUTE " + s.crash_msg; break
			if not s.grounded and not fly and u > -0.6: fly = true; lip = s.speed() * 3.6
			if fly and not s.grounded: t = s.air_time
			if fly and s.grounded and u > 1.5: imp = -pre.dot(s.normal); res = "ok"; if u < e.gap: res = "court"; 
			if res != "?": out.append("%s %.0f km/h : %s, %.0f m, %.1f s, choc %.0f%s" % [c[0], lip, res, u, t, imp, " [" + s.jump_info.trick.name + "]" if c[0] in ["360", "salto"] and s.jump_info.has("trick") else ""]); break
			s.events.clear()
		if res.begins_with("CHUTE"): out.append("%s %.0f km/h : %s (choc?)" % [c[0], lip, res])
		if res == "?": out.append("%s : pas de saut (u %.0f, sol %s)" % [c[0], (Vector2(s.pos.x, s.pos.z) - e.o).dot(e.f), s.grounded])
	print("TABLE %s s=%d plat %.0f m\n   %s" % [e.ligne, e.s, e.gap, "\n   ".join(PackedStringArray(out))])

func _rail(r) -> void:
	var out := []
	for c in [["droit", 0.0, 45.0], ["lent", 0.0, 25.0], ["vite", 0.0, 65.0], ["décalé", 0.8, 45.0], ["slide", 0.0, 45.0], ["swap", 0.0, 45.0], ["saute", 0.0, 45.0], ["270", 0.0, 45.0], ["flanc", 0.0, 40.0]]:
		_go(r, 12.0, c[1], c[2]); var on := false; var res := ""; var info := ""; var tm := 0.0
		if c[0] == "flanc": var q: Vector2 = r.o + r.f * r.len * 0.5 - r.w * 5.0; s.place(q.x, q.y, r.yaw); s.vel = (Vector3(r.w.x, 0, r.w.y) * 0.8 + Vector3(r.f.x, 0, r.f.y) * 0.6) * c[2] / 3.6; s.yaw = atan2(s.vel.x, s.vel.z)
		for i in 660:
			var u: float = (Vector2(s.pos.x, s.pos.z) - r.o).dot(r.f); var st := 0.0
			if c[0] == "slide" and s.riding: st = 1.0
			if c[0] == "swap" and s.riding: st = 1.0 if u < r.len * 0.5 else -1.0
			if c[0] == "270" and not s.grounded and not s.riding and not on and absf(s.spin) < 4.0: st = 1.0
			s.step(1.0 / 120.0, _inp({"steer": st, "jump": (c[0] == "270" and u < -0.2 and u > -5.0) or (c[0] == "saute" and s.riding and u > r.len * 0.3 and u < r.len * 0.5)}))
			if s.riding: on = true; tm += 1.0 / 120.0
			for ev in s.events:
				if ev == "crash": res = "CHUTE " + s.crash_msg
				if ev == "railed": info = "%s, %.0f m, %.1f s, +%d" % [s.rail_info.name, s.rail_info.len, s.rail_info.t, s.rail_info.pts]
				if ev == "metal": res += " touche"
				if ev == "stagger": res += " déséquilibre"
			s.events.clear()
			if res.begins_with("CHUTE"): break
		out.append("%s : %s%s, sort à %.0f km/h" % [c[0], (info if on else "RATÉ") if c[0] != "flanc" else "", res, s.speed() * 3.6])
	print("RAIL %s %s s=%d %.0f m\n   %s" % [r.ligne, "box" if r.box else "rail", roundi(P.where(r.o).x), r.len, "\n   ".join(PackedStringArray(out))])

func _run(l) -> void:
	var a := P.at(20.0); s.place(a.x, a.z, P.yaw_at(20.0)); s.vel = Vector3(sin(s.yaw), 0, cos(s.yaw)) * 5.0; var t := 0.0; var log := []; var falls := 0; var miss := 0
	for i in 120 * 110:
		var w := P.where(Vector2(s.pos.x, s.pos.z)); if w.x > 705.0 or (w.x < 0.0 and t > 3.0): break
		var g := P.at(minf(w.x + 14.0, 728.0), l[1] * smoothstep(70.0, 150.0, w.x) * (1.0 - smoothstep(660.0, 700.0, w.x))); var off := wrapf(atan2(g.x - s.pos.x, g.z - s.pos.z) - s.yaw, -PI, PI)
		s.step(1.0 / 120.0, _inp({"steer": clampf(-off * 2.2, -1.0, 1.0) if s.grounded else 0.0, "tuck": l[2] if w.x > 95.0 and w.x < 330.0 or w.x > 490.0 else 0.0, "push": 1.0 if s.speed() < 6.0 else 0.0})); t += 1.0 / 120.0
		for ev in s.events:
			if ev == "jump": pass
			if ev == "crash": falls += 1; log.append("CHUTE %s s %.0f v %.0f" % [s.crash_msg, w.x, w.y])
			if ev == "jumped": log.append("saut s %.0f à %.0f km/h, %.0f m %.1f s" % [w.x - s.jump_info.d, s.jump_info.d / s.jump_info.t * 3.6, s.jump_info.d, s.jump_info.t])
			if ev == "railed": log.append("%s %.0f m" % [s.rail_info.name, s.rail_info.len])
		s.events.clear()
	print("PASSAGE %s : %.0f s, chutes %d, fin s=%.0f\n   %s" % [l[0], t, falls, P.where(Vector2(s.pos.x, s.pos.z)).x, " | ".join(PackedStringArray(log))])
