extends SceneTree
# enregistre le vrai son du jeu, une situation par fichier, en temps réel et sans image : son.gd -- dossier situation…
var m; var s: Skier
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var out := a[0]
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; await process_frame
	m.set_process(false); s = m.skier; m.menu.close(); m.menu.page = ""; m.map_view.hide(); m.args["shot"] = "x"; m.frames = 1000
	var rec := AudioEffectRecord.new(); AudioServer.add_bus_effect(0, rec)
	for n in a.slice(1):
		var c := {"vmax": 65, "sec": 9.0, "in": {}, "pilot": false}; _start(n, c); m._sync_view(1.0); m._update_camera(1.0, true)
		await create_timer(0.3).timeout
		rec.set_recording_active(true)
		var t := 0.0; var last := Time.get_ticks_usec(); var acc := 0.0; var log := ""; var fr := 0; var cost := 0
		while t < c.sec:
			await process_frame
			var now := Time.get_ticks_usec(); var dt := minf((now - last) / 1e6, 0.1); last = now; t += dt; acc += dt; fr += 1
			if OS.has_environment("KMH") and int(t) != int(t - dt): print("KMH %s %d" % [n, s.speed() * 3.6])
			while acc > 1.0 / 120.0:
				acc -= 1.0 / 120.0
				var i: Dictionary = m._pilot() if c.pilot else {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false}
				i.merge(c.in, true)
				if n == "virages": i.steer = sin(t * 1.9) * 0.75
				s.step(1.0 / 120.0, i)
				for e in s.events:
					if e in ["crash", "tree", "bump", "branch", "land", "jump", "thud"]: log += " %.1f:%s" % [t, s.crash_msg if e == "crash" else e]
			m.crowd.update(dt, s.pos); m._process(dt)
			if OS.has_environment("SUIVI") and int(t) != int(t - dt): print("SON   %d s %d km/h étape %d %s" % [int(t), s.speed() * 3.6, m._route_i, s.pos])
			var q := Time.get_ticks_usec(); m.audio.update(0.0, s, false, m.station.lift_near, m.crowd.who, m.camera.position); cost += Time.get_ticks_usec() - q
		rec.set_recording_active(false); rec.get_recording().save_to_wav("%s/%s.wav" % [out, n])
		print("SON %-10s fin %d km/h, piste %.1f, %d i/s, calcul du son %.3f ms/image, %s" % [n, s.speed() * 3.6, s.on_piste, fr / t, cost / 1000.0 / fr, log.left(160)])
	quit()

## Belvédère puis Cachette, prise en route après `skip` secondes
func _run(c: Dictionary, skip: float) -> void:
	m._route.clear(); m._route_i = 0; s.place(m.spawn.x, m.spawn.z, 0.0); m._build_route(["Belvédère", "Cachette"]); m.args["vmax"] = str(c.vmax); c.pilot = true
	var b: Vector2 = m._route[1]; s.place(m.spawn.x, m.spawn.z, atan2(b.x - m.spawn.x, b.y - m.spawn.z))
	for i in int(skip * 120.0): s.step(1.0 / 120.0, m._pilot())
	s.events.clear()

func _route(id: String, c: Dictionary) -> void:
	for p in m.features.pistes:
		if p.id == id or String(p.name) == id:
			var l: Array = p.pts.duplicate()
			if m.core.height(l[0][0], l[0][1]) < m.core.height(l[-1][0], l[-1][1]): l.reverse()
			m._route.clear(); m._route_i = 0
			for q in l: if m.core.inside(q[0], q[1], 75.0): m._route.append(Vector2(q[0], q[1]))
			var a: Vector2 = m._route[0]; var b: Vector2 = m._route[1]; s.place(a.x, a.y, atan2(b.x - a.x, b.y - a.y)); break
	s.vel = Vector3(sin(s.yaw), 0, cos(s.yaw)) * float(c.vmax) / 3.6; m.args["vmax"] = str(c.vmax); c.pilot = true

## vers un objet, dans le sens de la pente
func _toward(p: Vector2, kmh: float) -> void:
	var g: Vector3 = m.core.normal(p.x, p.y, 6.0); var d := Vector2(g.x, g.z).normalized(); var f := p - d * 14.0
	s.place(f.x, f.y, atan2(d.x, d.y)); s.vel = Vector3(d.x, 0, d.y) * kmh / 3.6

## cherche un objet qu'on heurte vraiment, sans enregistrer, puis se remet devant
func _find(what: String, xs, zs, k0: int) -> void:
	for k in range(k0, k0 + 400):
		var p := Vector2(xs[k], zs[k]); _toward(p, 50.0)
		for i in 200:
			s.step(1.0 / 120.0, {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false})
			if s.events.has("crash"): break
		var ok: bool = s.events.has("crash") and s.crash_msg.begins_with(what); s.events.clear(); _toward(p, 50.0)
		if ok: return
	print("SON aucun ", what)

func _start(n: String, c: Dictionary) -> void:
	match n:
		"lent": c.vmax = 25; _run(c, 100.0)
		"crescendo": c.vmax = 110; m._route.clear(); m._route_i = 0; m._build_route(["Belvédère", "Cachette"]); _run(c, 68.0); s.vel = s.vel.normalized() * 6.0; c.sec = 16.0
		"piste": c.vmax = 60; _run(c, 78.0)
		"vite": c.vmax = 105; _run(c, 60.0)
		"virages": c.vmax = 60; _run(c, 78.0); c.pilot = false
		"freine": c.vmax = 80; _run(c, 78.0); c.in = {"brake": 1.0, "tuck": 0.0, "push": 0.0}; c.sec = 8.0
		"bosses": c.vmax = 40; _route("225831772", c)
		"poudreuse": s.place(560, 1330, 0); var g: Vector3 = m.core.normal(560, 1330, 6.0); s.place(560, 1330, atan2(g.x, g.z)); s.vel = Vector3(g.x, 0, g.z).normalized() * 12.0
		"sapin": _find("Sapin", m.forest.xs, m.forest.zs, 20000); c.sec = 4.0
		"rocher": _find("Rocher", m.rocks.xs, m.rocks.zs, 9000); c.sec = 4.0
		"piquet": var e: Array = m.station.props.of("JalonG").filter(func(q): return m.core.normal(q.o.x, q.o.z, 6.0).y < 0.997); _toward(Vector2(e[0].o.x, e[0].o.z), 40.0); c.sec = 4.0
		"saut": var k: Dictionary = m._kicks[0]; s.place(k.x - sin(k.yaw) * 22.0, k.z - cos(k.yaw) * 22.0, k.yaw); s.vel = Vector3(sin(k.yaw), 0, cos(k.yaw)) * 16.0; c.sec = 5.0
