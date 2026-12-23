extends SceneTree
# humain.gd part/parts modes graines [--ecrire=fichier] : clavier humain sur chaque parcours chronométré ; modes : tenu (↑ sans arrêt), souple (se relève pour tourner), balade, foret
# skieur « humain » au clavier : touches tout ou rien, réaction 0,2 s, erreur de visée ; vrai chrono et vraies médailles
var m
func human(s: Skier, path: PackedVector2Array, mode: String, sd: int, lim: float, c: Chrono, l: Dictionary) -> Dictionary:
	seed(sd)
	var k := 0; var t := 0.0; var falls := []; var key := 0; var up := false; var dn := false; var st := 0.0; var q := []; var noise := 0.0; var vs := 0.0; var n := 0; var vx := 0.0; var slow := 0.0; var was := false; var jumps := 0; var air := 0.0; var seen := false; var keys := 0
	while t < lim:
		var at := Vector2(s.pos.x, s.pos.z); var sp := s.speed()
		for j in range(k, mini(k + 14, path.size())): if path[j].distance_squared_to(at) < path[k].distance_squared_to(at): k = j
		if n % 6 == 0:                      # décision toutes les 0,1 s, appliquée 0,2 s plus tard
			noise = noise * 0.8 + randfn(0.0, 0.03)
			var la := maxi(2, int((6.0 + sp * 1.1) / 6.0)); var to := path[mini(k + la, path.size() - 1)] - at
			var vd := atan2(s.vel.x, s.vel.z) if sp > 3.0 else s.yaw
			var e := wrapf(vd - atan2(to.x, to.y), -PI, PI) + noise
			var nk := key
			if absf(e) > 0.10: nk = int(signf(e))
			elif absf(e) < 0.05 or signf(e) != float(key): nk = 0
			var bend := 0.0; var j2 := k + 2
			while j2 < path.size() - 4 and (j2 - k) * 6 < 20.0 + sp * 2.2: bend = maxf(bend, absf((path[j2 + 1] - path[j2]).angle_to(path[mini(j2 + 5, path.size() - 1)] - path[mini(j2 + 4, path.size() - 2)]))); j2 += 1
			var kmh := sp * 3.6; var u := false; var b := false
			match mode:
				"tenu": u = true
				"balade": u = kmh < 30.0; b = kmh > 65.0 or (absf(e) > 0.6 and kmh > 30.0)
				"souple": u = kmh < 42.0 or (absf(e) < 0.16 and nk == 0); b = absf(e) > 0.75 and kmh > 40.0
				"bon": u = absf(e) < 0.3; b = absf(e) > 0.45 and kmh > 45.0 or kmh > 135.0 - bend * 75.0
				"foret": u = kmh < 20.0; b = kmh > 40.0 or (absf(e) > 0.5 and kmh > 22.0)
				"rien": u = false
			q.append([nk, u, b])
			if q.size() > 2:
				var d: Array = q.pop_front()
				if d[0] != key: keys += 1
				key = d[0]; up = d[1]; dn = d[2]
		var want := float(key) * (lerpf(1.0, 0.7, smoothstep(11.0, 15.0, sp) * (0.0 if dn else 1.0)) if s.grounded else 1.0)
		st = move_toward(st, want, (7.0 if want == 0.0 else (9.0 if st * want < 0.0 else 4.0)) / 60.0)
		for h in 2: s.step(1.0 / 120.0, {"steer": st, "tuck": 1.0 if up else 0.0, "push": 1.0 if up else 0.0, "brake": 1.0 if dn else 0.0, "jump": false, "flip": 0.0})
		if s.events.has("crash"): falls.append("%s(%d,%d)%d" % [s.crash_msg, s.pos.x, s.pos.z, s.vel.length() * 3.6])
		if s.events.has("jumped"): jumps += 1
		s.events.clear(); t += 1.0 / 60.0; n += 1; vs += sp * 3.6; vx = maxf(vx, sp * 3.6)
		if sp < 5.5 and s.crash_t <= 0.0: slow += 1.0 / 60.0
		if not s.grounded: air += 1.0 / 60.0
		if c != null:
			m._track_run(1.0 / 60.0); seen = seen or c.live.any(func(r): return r.line == l)
			if str(c.shown.get("title", "")).begins_with(l.name + "  ·"): return {"t": c.shown.time, "falls": falls, "v": vs / n, "vx": vx, "slow": slow, "j": jumps, "keys": keys, "end": "ok"}
			if seen and c.live.filter(func(r): return r.line == l).is_empty(): return {"t": t, "falls": falls, "v": vs / n, "vx": vx, "slow": slow, "j": jumps, "keys": keys, "end": "ARRÊTÉ %d/%d" % [k, path.size()]}
		elif k >= path.size() - 2: break
	return {"t": t, "falls": falls, "v": vs / n, "vx": vx, "slow": slow, "j": jumps, "keys": keys, "end": "fin" if t < lim else "TEMPS"}
func _initialize() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier; var c: Chrono = m.chrono; c.save = false; c.best = {}; c.guide = {}
	var a := OS.get_cmdline_user_args(); var part := a[0].split("/"); var modes := a[1].split(","); var out := {}; var only: String = m.args.get("piste", "")
	for li in c.lines.size():
		if li % int(part[1]) != int(part[0]): continue
		var l: Dictionary = c.lines[li]; var res := {}
		if only != "" and not only.split(",").has(l.name.replace(" ", "_")): continue
		for md in modes:
			var mode := "foret" if l.has("glade") and md == "balade" else md; var runs := []
			for sd in int(a[2]):
				c.best = {}; var k: int = maxi(0, l.s0 - 4); var p: PackedVector2Array = l.p.slice(k); var d := p[1] - p[0]; m._depart(Vector3(p[0].x, 0, p[0].y), atan2(d.x, d.y)); s.events.clear()
				var r := human(s, p, mode, sd + 3, (420.0 if l.p.size() < 700 else 900.0), c, l); runs.append({"ok": r.end == "ok", "t": snappedf(r.t, 0.01), "falls": r.falls.size(), "v": r.v, "slow": r.slow, "ghost": c.best[l.name].ghost if r.end == "ok" else []})
				if r.end != "ok": print("HUMAIN ? %s %s %s %s" % [l.name, mode, r.end, r.falls])
			res[md] = runs
		out[l.name] = res
	if m.args.has("ecrire"): FileAccess.open(m.args["ecrire"], FileAccess.WRITE).store_string(JSON.stringify(out))
	quit()
