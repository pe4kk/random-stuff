extends SceneTree
# avec « --ecrire=dossier » : écrit les temps de médaille et la course d'exemple de chaque piste (un fichier par moitié ; à réunir dans data/chronos.json)
# avec « --tenu » : touche ↑ tenue du haut en bas, sans jamais freiner
# avec « --schuss » : descend le plus vite possible
# chrono.gd : liste des pistes chronométrées, puis un robot suit chacune d'elles : le chrono part, s'arrête en bas, et le jeu ne se met jamais en pause
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.set_process(false); m.menu.close(); var s: Skier = m.skier; var c: Chrono = m.chrono; c.save = false; c.best = {}; var ok := 0; var fast: bool = m.args.has("schuss"); var held: bool = m.args.has("tenu"); c.guide = {}; var out := {}
	var half := OS.get_cmdline_user_args(); var part := int(half[0].get_slice("/", 0)) if half.size() > 0 else -1; var by := int(half[0].get_slice("/", 1)) if half.size() > 0 and half[0].contains("/") else 2      # « 0/4 » : une piste sur quatre ; 0 ou 1 : une sur deux
	for li in c.lines.size():
		var l: Dictionary = c.lines[li]
		if (part >= 0 and li % by != part) or (half.size() > 1 and not half[1].begins_with("--") and not half[1].split(",").has(l.name.replace(" ", "_"))): continue
		var p: PackedVector2Array = l.p; var k: int = maxi(0, l.s0 - 3); var d := p[k + 1] - p[k]; m._depart(Vector3(p[k].x, 0, p[k].y), atan2(d.x, d.y)); s.events.clear(); var res := ""; var falls := 0; var t := 0.0; var seen := false
		for i in 60 * (420 if l.p.size() < 700 else 900):
			var q := Vector2(s.pos.x, s.pos.z)
			while k < p.size() - 1 and q.distance_to(p[k]) < maxf(8.0, s.speed() * 0.8): k += 1
			if l.has("free"):                                          # hors-piste : on ne remonte pas chercher un point manqué
				var bi := k; var bq := 1e9
				for j in range(maxi(0, k - 12), mini(p.size(), k + 25)): if p[j].distance_to(q) < bq: bq = p[j].distance_to(q); bi = j
				k = mini(p.size() - 1, maxi(k if k - bi < 12 else bi, bi + 3 + int(s.speed() * 0.15)))
			var a := p[k] - q; var e := wrapf(s.yaw - atan2(a.x, a.y), -PI, PI)
			var vm := 55.0 if not l.has("glade") and not l.has("free") else 36.0 if l.has("glade") else 46.0
			if fast:                                                    # freine avant les courbes : plus le tracé tourne dans les 60 m, moins il va vite
				var bend := 0.0; var j := k
				while j < p.size() - 4 and (j - k) * 6 < 60: bend = maxf(bend, absf((p[j + 1] - p[j]).angle_to(p[j + 3] - p[j + 2]))); j += 1
				vm = clampf(118.0 - bend * 130.0, 50.0, 118.0) if not l.has("glade") else 52.0
			if held: vm = 999.0
			for n in 2: s.step(1.0 / 120.0, {"steer": clampf(e * 2.4, -1, 1), "tuck": 1.0 if held else ((1.0 if absf(e) < 0.12 and s.speed() * 3.6 < vm - 6.0 else 0.0) if fast else 0.0), "push": 1.0 if s.speed() < 5.0 else 0.0, "brake": clampf((s.speed() * 3.6 - vm) / 12.0, 0, 1), "jump": false})
			if s.events.has("crash"): falls += 1
			s.events.clear(); m._track_run(1.0 / 60.0); t += 1.0 / 60.0; seen = seen or not c.live.is_empty()
			if c.shown.get("title", "").contains("arrivée"): res = c.shown.info.replace("\n", " / "); break
			if seen and c.live.is_empty(): res = "ARRÊTÉ : " + str(c.shown.get("info", "")); break
		if res.contains("temps"): ok += 1; out[l.name] = {"t": c.best[l.name].time, "falls": falls, "ghost": c.best[l.name].ghost}
		print("CHRONO %-24s %4d m, ligne ±%d/±%d : %s  %s (chutes %d)" % [l.name, (l.s1 - l.s0) * 6, l.a[2], l.b[2], GameMenu.fmt(c.best[l.name].time) if c.best.has(l.name) else "--", res if res != "" else "PAS FINI", falls], "" if res.contains("temps") else " à %s, point %d/%d, %d s" % [s.pos.round(), k, p.size(), t])
	if m.args.has("ecrire"): FileAccess.open(m.args["ecrire"] + "_%d.json" % part, FileAccess.WRITE).store_string(JSON.stringify(out))
	print("CHRONO %d / %d bouclés" % [ok, c.lines.size()]); m._restart(); var t0 := []
	for i in m.lifts.size():
		if m.lifts[i].has("line"): continue
		m._spawn_at_lift(i); var q := Vector2(s.pos.x, s.pos.z); var best := ""
		for l in c.lines:
			var f: float = (l.a[0] - q).dot(l.a[1])
			if f > 0.0 and f < 80.0 and q.distance_to(l.a[0]) < 80.0: best += " " + l.name
		t0.append(str(m.lifts[i].name) + " ->" + best)
	print("CHRONO départs : ", ", ".join(t0)); quit()
