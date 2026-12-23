## Les Arcs — Arc 1600 : scène principale (construite par code).
## Mode capture : godot --path . -- --shot=res://out.png --cam=x,y,z --look=x,y,z [--frames=8]
extends Node3D

var core: HeightField
var mid: HeightField
var far: HeightField
var terrain: Terrain
var mask: Mask
var forest: Forest
var skier: Skier
var body: SkierBody
var crouch := 0.2
var hud: PanelContainer
var hud_speed: Label
var hud_piste: Label
var hud_msg: Label
var tracks: Tracks
var wake: Wake
var bench: Bench
var spray: GPUParticles3D
var plume: GPUParticles3D          # poudreuse : grande gerbe d'éclats
var cloud: GPUParticles3D          # poudreuse : nuage léger qui reste derrière
var map_view: MapView
var mini_map: MapView
var cam_zoom := 1.0
var _snowy := 0.0
var features: Dictionary
var lifts: Array = []
var _piste_grid := {}
var _msg_t := 0.0
var audio: SkiAudio
var _plant_prev := 1.0
var camera: Camera3D
var cam_mode := 0
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_dir := Vector3.FORWARD
var acc := 0.0
var v_pos := Vector3.ZERO           # position, cap et inclinaison affichés : interpolés entre deux pas de physique
var v_yaw := 0.0
var v_lean := 0.0
var _p0 := []
var v_flip := 0.0
var _cork := 0.0                 # rotation désaxée
var _steep := 0.0                # 0..0.7 : raideur de la pente devant, au-delà de 14°
var _slow := 0.0                 # 0..1 : ralenti d'une grosse figure
var _rate := 1.0                 # vitesse du temps
var _show := 0.0                 # 0..1 : une figure est en cours (caméra, ralenti)
var _style := {"last": "", "n": 0}
var run := {}                       # descente libre en cours : temps, vitesse max, sauts…
var chrono: Chrono
var glades: Array = []
var _map_seen := false
var _wild: Array = []                 # tronçons des itinéraires : [a, b, nom]
var _area := ""                      # hors-piste : nom de l'itinéraire ou du lieu connu le plus proche
var _area_t := 0.0
var hud_title: Label
var hud_bar: ProgressBar
var _whoosh_t := 0.0
var _up := Vector3.UP               # redressement du skieur, lissé
var _air := 0.0
var _cam_off := Vector3.ZERO        # la caméra suit un écart lissé, jamais une position en retard
var _look_off3 := Vector3.ZERO
var hands := []
var burst: GPUParticles3D
var _kicks: Array = []
var parc: Parc
var home_spot := []                 # dernier point de départ choisi : [position, cap, message]
var spawn := Vector3.ZERO
var spawn_yaw := 0.0
const STEP := 1.0 / 120.0
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var monde: Monde
var _high := -1.0
var station: Station
var crowd: Crowd
var slalom: Slalom
var menu: GameMenu
var font: Font
var font_bold: Font
var ui: Control
var flakes: GPUParticles3D
var hud_badge: PanelContainer
var hud_alt: Label
var hud_time: Label
var hud_info: Label
var hud_panel: PanelContainer
var hud_fps: Label
var look_off := Vector2.ZERO        # regard libre (clic droit ou stick droit)
var rocks: Rocks
var solids: Solids
var args := {}
var frames := 0

func _ready() -> void:
	var _t0 := Time.get_ticks_msec(); (func(): _boot = (Time.get_ticks_msec() - _t0) / 1000.0).call_deferred()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for f in ["core_mask_low.png", "core_tint.png", "map.jpg", "sun_core.png", "sun_mid.png", "sun_far.png", "mid_tint.png", "mid_forest.png"]: ResourceLoader.load_threaded_request("res://data/" + f)      # grandes images : lues sur les autres cœurs pendant que le reste se prépare
	core = HeightField.new("res://data/core_low_%d.f32", 4096, 4096.0, Vector2(2048, 2048)); core.add_bumps("res://data/moguls.bin")
	parc = Parc.new(core); core.parc_box = parc.rect; core.parc = parc; add_child(parc)
	mid = HeightField.new("res://data/mid_low.f32", 1024, 8192.0)
	far = HeightField.new("res://data/far_low.f32", 2048, 40960.0)
	_environment()
	var tex := {
		"glow_map": load("res://data/glow.png"), "core_mask": load("res://data/core_mask_low.png"), "mid_forest": load("res://data/mid_forest.png"),
		"groom": _groom_texture(), "mogul": core.bumps, "mogul_at": core.bump_index,
		"core_tint": _raw_texture("res://data/core_tint.png"), "mid_tint": _raw_texture("res://data/mid_tint.png"),
		"sun_core": load("res://data/sun_core.png"), "sun_mid": load("res://data/sun_mid.png"), "sun_far": load("res://data/sun_far.png"),
	}
	terrain = Terrain.new(core, mid, far, tex)
	add_child(terrain)
	mask = Mask.new("res://data/core_mask_low.png", core)
	forest = Forest.new("res://data/forest.f32", core, mask); forest.sun = sun
	add_child(forest)
	skier = Skier.new(core, mask, forest)
	solids = Solids.new(core); _nature()
	font = load("res://fonts/BarlowCondensed-SemiBold.ttf"); font_bold = load("res://fonts/BarlowCondensed-Bold.ttf")
	features = JSON.parse_string(FileAccess.get_file_as_string("res://data/features.json"))
	station = Station.new(features, core, mid, mask, font_bold, solids)
	add_child(station); monde = Monde.new(core, station); monde.save = not (args.has("sim") or args.has("shot")); add_child(monde); monde.discovered.connect(_found); monde.star.connect(_star)
	parc.build(tex, station); skier.parc = parc
	for e in parc.mods: if e.kind == "table": lips.append(e.o)
	skier.station = station; solids.finish(); skier.solids = solids
	crowd = Crowd.new(features, core, mask, station); crowd.forest = forest; crowd.solids = solids; add_child(crowd)
	slalom = Slalom.new(features, core, station, font_bold); add_child(slalom)
	station.saplings(_saplings, _tree_mat)
	_find_spawn(); _closures()
	var tops := [Vector2(spawn.x, spawn.z)]
	for l in lifts: var q: Array = _start_near(l.top, str(l.name)); tops.append(Vector2(q[0].x, q[0].z))
	glades = []
	for g in JSON.parse_string(FileAccess.get_file_as_string("res://data/couloirs.json")):      # couloirs en forêt (tools/make_glades.py)
		var gl := PackedVector2Array(); for q in g.pts: gl.append(Vector2(q[0], q[1]))
		glades.append(gl)
	var wild := []                      # grands itinéraires hors-piste (tools/make_itineraires.py)
	for g in JSON.parse_string(FileAccess.get_file_as_string("res://data/itineraires.json")):
		var gl := PackedVector2Array(); for q in g.pts: gl.append(Vector2(q[0], q[1]))
		wild.append([str(g.nom), gl]); for i in gl.size() - 1: _wild.append([gl[i], gl[i + 1], str(g.nom)])
	chrono = Chrono.new(features, core, mask, station, font_bold, tops, glades, wild); add_child(chrono); chrono.save = not args.has("sim")
	home_spot = _first_spot()
	skier.place(spawn.x, spawn.z, spawn_yaw)
	body = SkierBody.new()
	add_child(body)
	tracks = Tracks.new(Mood.sun_dir(1))
	add_child(tracks); tracks.material.set_shader_parameter("sun_core", tex.sun_core)
	wake = Wake.new(core, tex.sun_core); add_child(wake)
	bench = Bench.new(); bench.core = core; bench.depart = _depart; add_child(bench)
	bench.finished.connect(func(t: String): _restart(true); menu.open("bench", {"text": t}))
	burst = _make_spray(); burst.one_shot = true; burst.explosiveness = 0.92; burst.amount = 700; burst.lifetime = 1.1
	var bp := burst.process_material as ParticleProcessMaterial
	bp.spread = 75.0; bp.initial_velocity_min = 1.5; bp.initial_velocity_max = 7.0; bp.scale_max = 1.7; bp.emission_box_extents = Vector3(0.5, 0.3, 0.7); add_child(burst)
	_kicks = JSON.parse_string(FileAccess.get_file_as_string("res://data/kickers.json"))
	for k in _kicks + JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json")):
		if k.get("lieu", "") != "vagues": lips.append(Vector2(k.x, k.z))
	spray = _make_spray()
	add_child(spray)
	plume = _make_spray(); plume.amount = 5200; plume.lifetime = 1.3; plume.visibility_aabb = AABB(Vector3(-40, -15, -40), Vector3(80, 35, 80)); add_child(plume)
	var pp := plume.process_material as ParticleProcessMaterial
	pp.gravity = Vector3(0, -6.0, 0); pp.damping_min = 1.5; pp.damping_max = 4.0; pp.spread = 24.0; pp.scale_min = 0.4; pp.scale_max = 1.5
	cloud = _make_cloud(); add_child(cloud)
	_index_pistes()
	audio = SkiAudio.new()
	add_child(audio)
	_inputs()
	_build_ui()
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.3
	camera.far = 120000.0
	add_child(camera)
	if args.has("cam"):
		var cam := _vec(args["cam"])
		if cam.y == 0.0: cam.y = _ground(cam.x, cam.z) + 3.0
		camera.position = cam
		var look := _vec(args.get("look", "700,0,0"))
		if look.y == 0.0: look.y = _ground(look.x, look.z) + 1.0
		camera.look_at(look)
	else:
		# mode capture du jeu : on laisse le skieur descendre quelques secondes (pilote simple)
		var sim := float(args.get("sim", "0"))
		var tsim := 0.0
		var since := 0.0
		var next_log := 0.0
		var log := args.has("log")
		var crashes := 0
		var off := 0.0
		if args.has("slalom"):
			slalom.save = false; _start_slalom(); slalom.state = "run"
			_route.append(Vector2(skier.pos.x, skier.pos.z))
			for g in slalom.gates: _route.append(g.c)
			_route.append(slalom.gates[-1].c + slalom.gates[-1].d * 30.0)
			slalom.finished.connect(func(r):
				print("SLALOM ", r)
				if args.has("ghost"): FileAccess.open(args["ghost"], FileAccess.WRITE).store_string(JSON.stringify(slalom.last_run)))
		elif sim > 0.0: _build_route(String(args.get("route", "Belvédère,Cachette")).split(","))
		while tsim < sim:
			skier.step(STEP, _pilot()); slalom.step(STEP, skier)
			for ev in skier.events:
				if ev == "jumped": print("SAUT %.1f s %d m" % [skier.jump_info.t, roundi(skier.jump_info.d)])
				if ev == "crash": crashes += 1; print("CHUTE t=%.1f %s (%d, %d)" % [tsim, skier.crash_msg, skier.pos.x, skier.pos.z])
			skier.events.clear()
			if skier.on_piste < 0.3: off += STEP
			tsim += STEP
			since += STEP
			if log and tsim >= next_log:
				next_log += 10.0
				var ps := _piste_at(skier.pos.x, skier.pos.z)
				print("t=%3d s  %3d km/h  alt %d  %s  (étape %d/%d)" % [roundi(tsim), roundi(skier.speed() * 3.6), roundi(skier.pos.y), str(ps[2]) if ps.size() > 0 else "-", _route_i, _route.size()])
			if since > 0.05:
				since = 0.0
				_sync_view(1.0); _update_body(0.05)
				_update_snow_fx()
			if slalom.state == "done": break
			if _route.size() > 0 and _route_i >= _route.size() - 1 and _route[-1].distance_to(Vector2(skier.pos.x, skier.pos.z)) < float(args.get("fin", "15")): break
		if log: print("FIN t=%.1f s, alt %d, chutes %d, hors-piste %.1f s" % [tsim, roundi(skier.pos.y), crashes, off])
		crowd.update(0.0, skier.pos)
		for i in 60: crowd.update(0.05, skier.pos)
		if args.has("cammode"): cam_mode = int(args["cammode"])
		_sync_view(1.0); _update_body(1.0)
		_update_camera(1.0, true)
		if args.has("kick"):              # --kick=n,vitesse,secondes : saute le tremplin n (Espace tenu) puis fige l'image
			var o := String(args["kick"]).split(","); var kk: Dictionary = _kicks[int(o[0])]
			skier.place(kk.x - sin(kk.yaw) * 22.0, kk.z - cos(kk.yaw) * 22.0, kk.yaw); skier.vel = Vector3(sin(kk.yaw), 0, cos(kk.yaw)) * float(o[1]) / 3.6
			_sync_view(1.0); _update_body(1.0); _update_camera(1.0, true)
			for i in int(float(o[2]) * 60.0):
				for q in 2: skier.step(STEP, {"steer": float(args.get("steer", "0")) if not skier.grounded else 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": true})
				if args.has("fall") and i == int(float(args["fall"]) * 60.0): skier._crash("Chute")
				_sync_view(1.0); _update_body(1.0 / 60.0); _update_camera(1.0 / 60.0, false); _update_snow_fx()
		if args.has("choc"):              # --choc=skieur|sapin|rocher|sol,km/h,décalage (m),secondes après le contact
			var o := String(args["choc"]).split(","); var c := Vector2.ZERO; var hit := -1.0; var wt := crowd.who[0]
			if o[0] == "sapin": var i := int(args.get("num", "20000")); c = Vector2(forest.xs[i], forest.zs[i])
			elif station.props.of(o[0]).size() > 0: var l := station.props.of(o[0]); var e: Dictionary = l[int(args.get("num", "0")) % l.size()]; c = Vector2(e.o.x, e.o.z)
			elif o[0] == "mur": var l: Array = station._polys.values(); c = l[int(args.get("num", "0")) % l.size()][0].c
			elif o[0] == "rocher": var i := int(args.get("num", "9000")); c = Vector2(rocks.xs[i], rocks.zs[i])
			else: c = Vector2(skier.pos.x, skier.pos.z)
			var nn := core.normal(c.x, c.y, 6.0); var dr := Vector2(nn.x, nn.z).normalized(); var from := c - dr * 9.0 + Vector2(-dr.y, dr.x) * float(o[2])
			for w in crowd.who: w.path = -1; w.n.visible = false; w.pos = skier.pos
			if o[0] == "skieur": wt.path = 0; wt.pos = Vector3(c.x, core.height(c.x, c.y), c.y); wt.vel = Vector3(dr.x, 0, dr.y) * 4.0; wt.yaw = atan2(dr.x, dr.y) + 0.5; wt.fall = 0.0; wt.cool = 0.0; wt.n.visible = true; crowd._stand(wt, nn, 0.1, 0.02)
			skier.place(from.x, from.y, atan2(dr.x, dr.y)); skier.vel = Vector3(dr.x, 0, dr.y) * float(o[1]) / 3.6
			var film := String(args.get("film", "")).split("/"); var fi := 0; set_process(not args.has("film")); set_physics_process(not args.has("film"))
			_sync_view(1.0); _update_body(1.0); _update_camera(1.0, true)
			for i in 900:
				skier.step(STEP, {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false})
				if o[0] == "sol" and i == 60: skier._crash("Chute")
				if i % 2 == 0:
					if o[0] == "skieur" and hit < 0.0 and wt.fall <= 0.0:
						wt.pos += wt.vel / 60.0; wt.pos.y = core.height(wt.pos.x, wt.pos.z); crowd._stand(wt, nn, 0.1, 0.02)
					crowd._me = skier.pos
					if wt.fall > 0.0: crowd._tumble(wt, 1.0 / 60.0)
					var touched := station.props.hits.size() > 0; _objects(1.0 / 60.0)
					if hit < 0.0 and touched: hit = skier.t; print("CONTACT objet, vitesse %d km/h" % roundi(skier.speed() * 3.6))
					_bump(); _sync_view(1.0); _update_body(1.0 / 60.0); _update_camera(1.0 / 60.0, false); _update_snow_fx()
				if hit < 0.0 and (skier.wobble > 0.0 or skier.crash_t > 0.0): hit = skier.t; print("CONTACT chute=%s vitesse %d km/h" % [skier.crash_t > 0.0, roundi(skier.speed() * 3.6)])
				if hit >= 0.0 and args.has("film") and skier.t - hit >= float(film[0]):      # --film=t1/t2/… : une image par instant, en un seul lancement
					_side_view(); terrain.update(camera.position); forest.see_through(camera.position, v_pos + Vector3(0, 0.7, 0)); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png("%s_%d.png" % [args["shot"], fi]); fi += 1; film.remove_at(0)
					if film.is_empty(): get_tree().quit(); return
				if hit >= 0.0 and not args.has("film") and skier.t - hit >= float(o[3]): break
			crowd.set_process(false)
		_side_view()
		if args.has("turn"):       # pose de virage imposée
			skier.lean = float(args["turn"]); _sync_view(1.0); _update_body(1.0)
	station.finish(); station.update(0.0, camera.position)
	terrain.update(camera.position)
	if args.has("page"): menu.open(args["page"], {"start": home_spot[3], "vmax": 84, "dist": 3150.0, "drop": 512, "jumps": 5, "best_jump": 17, "falls": 0, "time": 71.42, "medal": "ARGENT", "record": true, "old": 73.0, "best": 71.42, "missed": 0})
	elif args.has("plan"): _toggle_map(true); map_view.move_sel(Vector2.LEFT)
	elif not (args.has("shot") or args.has("sim") or args.has("cam")): _menu("home")

func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

func _ground(x: float, z: float) -> float:
	if core.inside(x, z, 10.0): return core.height(x, z)
	if mid.inside(x, z, 10.0): return mid.height(x, z)
	return far.height(x, z)

## image utilisée telle quelle (sans compression ni niveaux réduits)
func _raw_texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image((load(path) as Texture2D).get_image())

func _groom_texture() -> ImageTexture:
	var b := FileAccess.get_file_as_bytes("res://data/groom.f16")
	return ImageTexture.create_from_image(Image.create_from_data(2048, 2048, false, Image.FORMAT_RGH, b))

func _environment() -> void:
	sky_mat = ShaderMaterial.new(); sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.71
	env.tonemap_white = 6.0
	env.ambient_light_energy = 0.74
	env.ambient_light_sky_contribution = 0.3
	env.ambient_light_color = Color(0.58, 0.70, 0.94)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.16
	env.adjustment_contrast = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_hdr_threshold = 1.4
	# perspective aérienne : les montagnes lointaines prennent la couleur du ciel ; brume froide dans la vallée
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00011
	env.fog_aerial_perspective = 0.85
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.70, 0.83, 0.95)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.90, 0.76)
	sun.light_energy = 3.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 600.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_split_1 = 0.035; sun.directional_shadow_split_2 = 0.12; sun.directional_shadow_split_3 = 0.40
	sun.shadow_blur = 0.6; sun.shadow_normal_bias = 2.5; sun.shadow_bias = 0.03; sun.light_angular_distance = 0.0      # ombres nettes, collées aux skis
	add_child(sun)

## sapins et rochers à facettes (models/nature.glb)
var _saplings := []
var _trees := []                    # familles d'arbres, dans l'ordre du réglage « Sapins »
var _tree_i := 0
var _tree_mat: Material
func _nature() -> void:
	var kit := {}
	var g: Node3D = load("res://models/nature.glb").instantiate()
	for mi in g.find_children("*", "MeshInstance3D", true, false): kit[String(mi.name)] = mi.mesh
	g.free()
	var tree_mat := ShaderMaterial.new(); tree_mat.shader = load("res://shaders/lowpoly.gdshader")
	tree_mat.set_shader_parameter("sun_core", load("res://data/sun_core.png"))
	var rock_mat := tree_mat.duplicate(); rock_mat.set_shader_parameter("snow_on_top", 1.0)
	var g2: Node3D = load("res://models/sapins.glb").instantiate()
	for mi in g2.find_children("*", "MeshInstance3D", true, false): kit[String(mi.name)] = mi.mesh
	g2.free(); var real := []
	for l in ["Tuile", "Loin", "Tres", "Pres", "Moyen"]:
		for n in ["Poudre", "Charge", "Cembro", "Meleze"]: real.append(kit[l + n])
	_trees.append(real)
	for l in "CEBDA": _trees.append(["Sapin0", "Sapin1", "Sapin2", "Sapin0", "Loin0", "Loin1", "Loin2", "Loin0", "Tres0", "Tres1", "Tres2", "Tres0"].map(func(n): return kit[n + "_" + l]))
	_tree_mat = tree_mat; _saplings = _trees[0].slice(0, 3)      # niveau 60-130 m : l'ancien indice donnait le modèle des lointains à 2 m de l'œil
	forest.build(tree_mat, _trees[0])
	rocks = Rocks.new("res://data/rocks.f32", core, rock_mat, ["Roche0", "Roche1", "Roche2", "Roche3", "Petite0", "Petite1", "Petite2", "Petite3"].map(func(n): return kit[n]), kit["Talus"])
	add_child(rocks)
	_cliffs(rock_mat)
	skier.rocks = rocks; solids.rocks = rocks

## parois rocheuses : triangles francs (data/cliffs.bin), par blocs de 256 m
func _cliffs(rock_mat: ShaderMaterial) -> void:
	var m := rock_mat.duplicate() as ShaderMaterial; m.set_shader_parameter("cliff", 1.0); m.set_shader_parameter("snow_on_top", 0.0)
	var f := FileAccess.open("res://data/cliffs.bin", FileAccess.READ)
	var hard := []
	for i in f.get_32():
		var n := f.get_32(); var c := Vector3(f.get_float(), f.get_float(), f.get_float())
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array(); hard.append([arr[Mesh.ARRAY_VERTEX], c]); arr[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		var me := ArrayMesh.new(); me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new(); mi.mesh = me; mi.material_override = m; mi.position = c; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.visibility_range_end = 3400.0; mi.add_to_group("falaises")
		add_child(mi)
	solids.add_cliffs(hard)

## trois niveaux : ce qui coûte cher (ombres, lissage, résolution) baisse, le décor reste le même
func _apply_options() -> void:
	Mood.apply(int(args.get("mood", menu.opts.mood)), env, sky_mat, sun, [terrain.material], tracks.material, cloud.draw_pass_1.surface_get_material(0))
	var ti := clampi(int(args.get("arbres", menu.opts.trees)), 0, 5)
	if ti != _tree_i: _tree_i = ti; forest.restyle(_trees[ti]); station.restyle(_trees[ti].slice(0, 3))
	var q := int(menu.opts.quality)
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q < 2 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.67, 0.85, 1.0][q]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096][q], true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [180.0, 350.0, 600.0][q]
	env.ssao_enabled = q > 1      # à lui seul un tiers du rendu du terrain
	env.glow_enabled = q > 0
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(menu.opts.volume))))
	hud_fps.visible = bool(menu.opts.fps)
	body.set_bag(int(args.get("sac", menu.opts.get("bag", 1))) > 0); body.lens(clampi(int(args.get("masque", menu.opts.get("lens", 0))), 0, SkierBody.LENS.size() - 1))
	var w := clampi(int(args.get("tenue", menu.opts.get("wear", 0))), 0, Monde.WEAR.size() - 1)
	body.wear(w if args.has("tenue") or monde.total_stars().x >= int(Monde.WEAR[w][1]) else 0)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not menu.visible:
		look_off = (look_off - e.relative * 0.0035).clamp(Vector2(-2.6, -0.7), Vector2(2.6, 0.8))
	if e is InputEventMouseButton and e.pressed and not map_view.visible and not menu.visible:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: cam_zoom = clampf(cam_zoom / 1.1, 0.5, 2.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam_zoom = clampf(cam_zoom * 1.1, 0.5, 2.5)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	# en pleine figure, sur un grand saut, le temps s'étire un peu ; jamais pendant le slalom
	var act := 0.0 if skier.grounded or skier.crash_t > 0.0 or not skier.big else clampf(maxf(absf(skier.spin_v) / 5.0, maxf(1.0 if skier.flip_way != 0 else 0.0, skier.grab)), 0.0, 1.0)
	_show = move_toward(_show, act, dt * (4.0 if act > _show else 2.5))
	_slow = move_toward(_slow, 1.0 if skier.epic() and skier.eta > 0.42 else 0.0, dt * 3.2)
	var free := slalom.state == "off" and not args.has("sim") and int(menu.opts.get("slow", 1)) == 1 and not bench.on
	_rate = 1.0 - maxf(0.34 * _show * smoothstep(0.20, 0.55, skier.eta) * (0.0 if skier.grounded else 1.0), 0.64 * smoothstep(0.0, 1.0, _slow)) if free else 1.0
	dt *= _rate
	if not args.has("cam"):
		if map_view.visible:
			for e in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
				if Input.is_action_just_pressed(e[0]): map_view.move_sel(e[1])
			if Input.is_action_just_pressed("ui_accept") and map_view.sel >= 0: _spawn_at_lift(map_view.sel)
		if Input.is_action_just_pressed("lift") and not menu.visible and not map_view.visible: _ride()
		if Input.is_action_just_pressed("replace") and skier.crash_t <= 0.0 and skier.grounded and not menu.visible and not map_view.visible and slalom.state != "count": _replace_here()
		if bench.on:
			if Input.is_action_just_pressed("quit") or Input.is_action_just_pressed("map"): bench.stop(); _apply_options(); _restart(true); menu.open("options")
		elif Input.is_action_just_pressed("quit") or (menu.visible and Input.is_action_just_pressed("ui_cancel")):
			if map_view.visible: _toggle_map(false)
			elif menu.page in ["options", "bench"]: _menu("back")
			elif menu.page == "pause": _menu("resume")
			elif not menu.visible: _open_pause()
		if Input.is_action_just_pressed("map") and not menu.visible and not bench.on: _toggle_map(not map_view.visible)
		if Input.is_action_just_pressed("reset") and not menu.visible and not bench.on: _restart()
		if Input.is_action_just_pressed("camera") and not menu.visible: cam_mode = (cam_mode + 1) % 3; _message(["Caméra proche", "Caméra large", "Première personne"][cam_mode], 1.0)
		var frozen := menu.visible or map_view.visible
		var hold := frozen or slalom.state == "count"
		var inp := {
			"steer": _steer_axis(dt), "tuck": Input.get_action_strength("tuck"),
			"brake": Input.get_action_strength("brake"), "push": Input.get_action_strength("tuck"), "jump": Input.is_action_pressed("jump"),
			"flip": (Input.get_action_strength("tuck") - Input.get_action_strength("brake")) if slalom.state == "off" else 0.0,
		}
		if bench.on: inp = bench.input()
		if not args.has("shot") and not hold:
			acc += dt
			while acc >= STEP:
				_p0 = [skier.pos, skier.yaw, skier.lean, skier.flip]
				skier.step(STEP, inp); slalom.step(STEP, skier); acc -= STEP
			_track_run(dt)
		_sync_view(acc / STEP if not hold else 1.0)
		if not frozen:
			slalom.frame(dt)
			if not args.has("shot"):
				crowd.update(dt, skier.pos)
				_bump()
		var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.2: look_off = look_off.lerp(Vector2(-stick.x * 2.4, -stick.y * 0.7), minf(1.0, dt * 6.0))
		elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): look_off = look_off.lerp(Vector2.ZERO, minf(1.0, dt * 4.0))
		if Input.is_action_just_pressed("fullscreen"):
			var w := get_window()
			w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN
		if Input.is_action_just_pressed("mute"):
			audio.toggle_mute(); _message("Son coupé" if audio.muted else "Son activé", 1.2)
		for ev in skier.events:
			if ev == "crash":
				run["falls"] = run.get("falls", 0) + 1
				_message(skier.crash_msg, 2.0); audio.crash(skier.crash_msg, skier.force); _puff(0.4 + 0.6 * skier.force)
			if ev == "trick": audio.play("whoosh", 0.45)
			if ev == "grab": audio.play("pole", 0.25)
			if ev == "jump": audio.play("jump", _loud(0.8))
			if ev == "jumped": _jumped(skier.jump_info)
			if ev == "railon": audio.play("metal", _loud(0.45), 1.15); _puff(0.12)
			if ev == "railed": _railed(skier.rail_info)
			if ev == "metal": audio.play("metal", _loud(0.7))
			if ev == "land": _puff(0.5)
			if ev == "thud": _puff(clampf(skier.thud / 10.0, 0.25, 0.8)); audio.play("land", clampf(skier.thud / 9.0, 0.3, 1.0))
			if ev == "stagger": audio.play("land", 0.35); _puff(0.3)
			if ev == "near": _near()
			if ev == "crash": _brush = [0, 0.0]
			if ev == "branch": audio.play("branch", _loud(0.9)); _shed(skier.shaken, 0.35)
			if ev == "tree": audio.play("tree", 0.4 + 0.5 * skier.force); _shed(skier.shaken, 0.4 + 0.6 * skier.force)
			if ev == "bump": audio.play("rock" if skier.on_rock > 0 else "land", _loud(0.8))
			if ev == "rise": _puff(0.25)
			if ev == "land": audio.play("land", _loud(1.0))
			if ev == "edgewarn": _message("Attention : les carres décrochent !", 1.0)
		skier.events.clear()
		for n in slalom.sounds: audio.play(n, 0.8)
		slalom.sounds.clear()
		_whoosh_t -= dt
		if _whoosh_t <= 0.0 and skier.speed() > 11.0 and not frozen:
			var tn := forest.nearest(skier.pos.x, skier.pos.z, 3.2)
			if tn.i >= 0: audio.play("whoosh", _loud(0.9)); _whoosh_t = 0.35
		_objects(dt); _edge(dt)
		if not args.has("side"):
			_update_body(dt)
			_update_camera(dt, false)
		forest.see_through(camera.position, v_pos + Vector3(0, 0.7, 0))
		_update_snow_fx()
		_update_hud(dt)
		if skier.plant < _plant_prev - 0.5: audio.play("pole", _loud(0.6))
		_plant_prev = skier.plant
		Mood.sea(int(args.get("mood", menu.opts.mood)), camera.position.y)
		audio.slow = _rate
		audio.update(dt, skier, frozen, station.lift_near, crowd.who, camera.position)
	if not (menu.visible and menu.page != "home") and not map_view.visible: station.update(dt, camera.position)
	var fs := clampf((skier.speed() - 6.0) / 22.0, 0.0, 1.0)
	flakes.global_position = camera.position + skier.vel * 0.45; flakes.speed_scale = _rate
	(flakes.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("vel", skier.vel)
	_shade(dt)
	flakes.amount_ratio = 0.15 + 0.85 * fs
	var hi := roundf(smoothstep(2100.0, 3150.0, v_pos.y) * 24.0) / 24.0      # par paliers : le ciel n'est repeint que lorsqu'il change
	if hi != _high: _high = hi; sky_mat.set_shader_parameter("high", hi)
	terrain.update(camera.position)
	frames += 1
	if args.has("profil"): _profile()
	if args.has("mesure"): _mesure()
	if args.has("shot") and frames == int(args.get("frames", "8")):
		get_viewport().get_texture().get_image().save_png(args["shot"])
		print("capture : ", args["shot"])
		if args.has("stats"):
			print("STATS triangles %d, objets %d, image %.0f ms" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), 1000.0 / maxf(0.01, Engine.get_frames_per_second())])
		get_tree().quit()

## --mesure : temps de rendu mesuré (carte graphique, processeur), médiane sur 9 images (--sans=rochers : sans cette famille)
var _mes := [[], []]
var _boot := 0.0
func _mesure() -> void:
	var vp := get_viewport().get_viewport_rid()
	if frames == 4: RenderingServer.viewport_set_measure_render_time(vp, true)
	if frames == 5 and args.has("sans"):
		var g := String(args["sans"])
		if g == "ombres": sun.shadow_enabled = false
		elif g == "ciel": env.background_mode = Environment.BG_COLOR
		elif g == "ssao": env.ssao_enabled = false
		elif g == "lueur": env.glow_enabled = false
		elif g == "falaises": get_tree().set_group("falaises", "visible", false)
		else: ({"terrain": terrain, "sapins": forest, "rochers": rocks, "station": station, "skieurs": crowd}[g] as Node3D).visible = false
	if frames < 10: return
	_mes[0].append(RenderingServer.viewport_get_measured_render_time_gpu(vp)); _mes[1].append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	if _mes[0].size() == 9:
		_mes[0].sort(); _mes[1].sort(); print("PROFIL mesure : graphique %.1f ms, processeur %.2f ms, chargement %.1f s" % [_mes[0][4], _mes[1][4], _boot]); get_tree().quit()

## --profil : coût de chaque famille d'objets, en la masquant tour à tour
var _prof := {}
func _profile() -> void:
	var groups := {"rien": null, "terrain": terrain, "sapins": forest, "rochers": rocks, "station": station, "skieurs": crowd, "joueur": body, "traces": tracks}
	var k := (frames - 6) / 4
	if frames < 6: return
	if (frames - 6) % 4 == 3 and k < groups.size():
		_prof[groups.keys()[k]] = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	if (frames - 6) % 4 == 0:
		for n in groups.values():
			if n: n.visible = true
		if k < groups.size() and groups.values()[k]: groups.values()[k].visible = false
	if k == groups.size():
		var t: Array = _prof["rien"]
		print("PROFIL total %d triangles, %d appels" % [t[0], t[1]])
		for g in _prof:
			if g != "rien": print("PROFIL   %-9s %8d triangles  %5d appels" % [g, t[0] - _prof[g][0], t[1] - _prof[g][1]])
		get_tree().quit()

# --------------------------------------------------------------- jeu
func _find_spawn() -> void:
	var f := features
	for l in f["lifts"]:
		var pts: Array = l["pts"]
		var a := Vector2(pts[0][0], pts[0][1])
		var b := Vector2(pts[-1][0], pts[-1][1])
		# OSM ne garantit pas le sens : le sommet est l'extrémité la plus haute
		if _ground(a.x, a.y) > _ground(b.x, b.y):
			var t := a; a = b; b = t
		if core.inside(b.x, b.y, 60.0): lifts.append({"name": l["name"], "top": b, "bottom": a})
	# départ : sommet du télésiège Mont-Blanc, sur Belvédère (vers Cachette) ; la piste Mont-Blanc part juste en dessous
	for l in lifts:
		if l.name == "Mont-Blanc":
			var st := _start_near(l.top, "Belvédère")
			spawn = st[0]
			spawn_yaw = st[1]

## point de départ sur la piste la plus proche d'un sommet, tourné vers l'aval : [position, cap]
func _start_near(top: Vector2, prefer := "") -> Array:
	# point dégagé d'une piste, à l'écart de la gare et du bord, d'où ça descend vraiment
	var bst := []; var bs := 1e9
	for p in features["pistes"]:
		if p.get("area", false) or p["diff"] == "park": continue
		var pts: Array = p["pts"]
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1]); var b := Vector2(pts[k + 1][0], pts[k + 1][1]); var ln := a.distance_to(b)
			if ln < 0.5 or minf(a.distance_to(top), b.distance_to(top)) > 200.0 + ln: continue
			var s := 0.0
			while s < ln:
				var c := a.lerp(b, s / ln); s += 5.0
				var dt := c.distance_to(top)
				if dt > 180.0 or not core.inside(c.x, c.y, 130.0) or mask.piste(c.x, c.y) < 0.8 or forest.nearest(c.x, c.y, 5.0).d < 4.0 or not station.hit(c, 5.0, core.height(c.x, c.y) + 1.0).is_empty(): continue
				var d := (b - a) / ln
				if core.height(a.x, a.y) < core.height(b.x, b.y): d = -d
				var drop := core.height(c.x, c.y) - core.height(c.x + d.x * 30.0, c.y + d.y * 30.0)
				var back := c - d * 7.0
				if drop < 2.0 or not station.hit(back, 2.0, core.height(back.x, back.y) + 3.0).is_empty(): continue
				var sc := dt - (60.0 if p["name"] == prefer else 0.0) + maxf(0.0, 35.0 - dt) * 3.0
				if sc < bs: bs = sc; bst = [Vector3(c.x, 0, c.y), atan2(d.x, d.y)]
	if not bst.is_empty(): return bst
	var best := []
	var bd := 140.0
	for p in features["pistes"]:
		if p.get("area", false): continue
		var pts: Array = p["pts"]
		for k in pts.size():
			var d := Vector2(pts[k][0], pts[k][1]).distance_to(top)
			if d > 140.0: continue
			if p["name"] == prefer: d -= 1000.0      # la piste demandée passe avant les autres
			if d < bd: bd = d; best = [pts, k]
	if best.is_empty():
		var n := core.normal(top.x, top.y, 6.0)
		var dn := Vector2(n.x, n.z).normalized()
		return [Vector3(top.x + dn.x * 22.0, 0, top.y + dn.y * 22.0), atan2(dn.x, dn.y)]
	var line: Array = best[0]
	var i: int = best[1]
	var here := Vector2(line[i][0], line[i][1])
	# sens de la descente : le voisin le plus bas
	var j := mini(i + 1, line.size() - 1)
	var q := maxi(i - 1, 0)
	if j == i or (q != i and core.height(line[q][0], line[q][1]) < core.height(line[j][0], line[j][1])): j = q
	var to := Vector2(line[j][0], line[j][1])
	return [Vector3(here.x, 0, here.y), atan2(to.x - here.x, to.y - here.y)]

# --------------------------------------------------------------- pilote automatique (tests)
## --route=Belvédère,Cachette : suit ces pistes depuis le départ ; sert aux captures et au testeur
var _route := PackedVector2Array()
var _route_i := 0

func _build_route(names: PackedStringArray) -> void:
	var cur := Vector2(spawn.x, spawn.z)
	for ni in names.size():
		var used := {}
		while true:
			# tronçon de cette piste qui passe au plus près de la position courante
			var bw := -1
			var bk := 0
			var bd := 120.0 if _route.is_empty() else 60.0
			for w in features["pistes"].size():
				var p: Dictionary = features["pistes"][w]
				if used.has(w) or p.get("area", false) or p["name"] != names[ni]: continue
				for k in p["pts"].size() - 1:
					var d := Vector2(p["pts"][k][0], p["pts"][k][1]).distance_to(cur)
					if d < bd: bd = d; bw = w; bk = k
			if bw < 0: break
			used[bw] = true
			var pts: Array = features["pistes"][bw]["pts"]
			var switched := false
			for k in range(bk, pts.size()):
				cur = Vector2(pts[k][0], pts[k][1])
				_route.append(cur)
				if ni + 1 < names.size() and _starts_here(names[ni + 1], cur):
					switched = true; break
			if switched: break

func _starts_here(piste: String, at: Vector2) -> bool:
	for p in features["pistes"]:
		if p["name"] == piste and not p.get("area", false) and Vector2(p["pts"][0][0], p["pts"][0][1]).distance_to(at) < 20.0: return true
	return false

func _pilot() -> Dictionary:
	if _route.is_empty():
		return {"steer": 0.0, "tuck": 0.0, "brake": 0.0, "push": 0.0, "jump": false}
	var here := Vector2(skier.pos.x, skier.pos.z)
	var sp := skier.speed()
	if args.has("slalom") and slalom.next < slalom.gates.size():
		# slalom : vise la porte suivante, en préparant déjà celle d'après
		var g: Dictionary = slalom.gates[slalom.next]
		var g2: Dictionary = slalom.gates[mini(slalom.next + 1, slalom.gates.size() - 1)]
		var dd: float = (g.c - here).dot(g.d)
		var aim: Vector2 = g.c + (g.c - g2.c).project(Vector2(-g.d.y, g.d.x)).limit_length(2.0) + g.d * 3.0
		if dd < 5.0: aim = aim.lerp(g2.c, 0.35)
		var er := wrapf(atan2(aim.x - here.x, aim.y - here.y) - atan2(skier.vel.x, skier.vel.z) if sp > 3.0 else 0.0, -PI, PI)
		var vm := float(args.get("vmax", "60")) / 3.6
		return {"steer": clampf(-er * 4.0, -1.0, 1.0), "tuck": 1.0 if absf(er) < 0.15 and sp < vm * 0.9 else 0.0, "brake": 0.6 if sp > vm else 0.0, "push": 1.0 if sp < 5.0 else 0.0, "jump": false}
	while _route_i < _route.size() - 1 and _route[_route_i].distance_to(here) < 9.0 + sp * 0.7: _route_i += 1
	var to := _route[_route_i] - here
	var e := wrapf(atan2(to.x, to.y) - skier.yaw, -PI, PI)
	var vmax := float(args.get("vmax", "60")) / 3.6
	return {"steer": clampf(-e * 2.5, -1.0, 1.0), "tuck": 1.0 if absf(e) < 0.2 and sp < vmax * 0.8 else 0.0,
		"brake": 1.0 if sp > vmax or (absf(e) > 0.7 and sp > 8.0) else 0.0, "push": 1.0 if sp < 5.0 else 0.0, "jump": false}

func _inputs() -> void:
	var keys := {"left": [KEY_LEFT, KEY_A, KEY_Q], "right": [KEY_RIGHT, KEY_D], "tuck": [KEY_UP, KEY_W, KEY_Z], "brake": [KEY_DOWN, KEY_S],
		"jump": [KEY_SPACE], "reset": [KEY_R], "replace": [KEY_T], "camera": [KEY_C], "quit": [KEY_ESCAPE], "map": [KEY_M], "mute": [KEY_N], "lift": [KEY_E], "fullscreen": [KEY_F11]}
	for act in keys:
		if not InputMap.has_action(act): InputMap.add_action(act, 0.15)
		for k in keys[act]:
			var e := InputEventKey.new()
			# direction : position des touches ; lettres (M, N, R, C) : ce qui est écrit dessus, AZERTY compris
			if act in ["left", "right", "tuck", "brake"]: e.physical_keycode = k
			else: e.keycode = k
			InputMap.action_add_event(act, e)
	var pads := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "tuck": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for act in pads:
		var j := InputEventJoypadMotion.new(); j.axis = pads[act][0]; j.axis_value = pads[act][1]; InputMap.action_add_event(act, j)
	var b := InputEventJoypadButton.new(); b.button_index = JOY_BUTTON_A; InputMap.action_add_event("jump", b)
	for e in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["quit", JOY_BUTTON_START], ["camera", JOY_BUTTON_Y], ["reset", JOY_BUTTON_X], ["map", JOY_BUTTON_BACK], ["brake", JOY_BUTTON_B], ["replace", JOY_BUTTON_LEFT_SHOULDER], ["lift", JOY_BUTTON_RIGHT_SHOULDER]]:
		var jb := InputEventJoypadButton.new(); jb.button_index = e[1]; InputMap.action_add_event(e[0], jb)

## vue de côté pour les captures
func _side_view() -> void:
	if args.has("side"):
		# --side=angle,distance,hauteur visée : tourne autour du skieur (0 = de face, 90 = sa gauche)
		var o := String(args["side"]).split(",")
		var ang := skier.yaw + deg_to_rad(float(o[0]))
		var dist := float(o[1]) if o.size() > 1 else 3.7
		var ty := float(o[2]) if o.size() > 2 else 0.8
		camera.position = skier.pos + Vector3(sin(ang), 0, cos(ang)) * dist + Vector3(0, ty + dist * 0.08, 0)
		camera.position.y = maxf(camera.position.y, _ground(camera.position.x, camera.position.z) + 0.4)
		camera.look_at(skier.pos + Vector3(0, ty, 0))

## objets touchés pendant cette image : bruit, neige, mouvement
## volume d'un petit bruit : il grandit avec la vitesse, comme la glisse
func _loud(top: float) -> float: return top * lerpf(0.15, 1.0, clampf(skier.speed() / 28.0, 0.0, 1.0))

func _objects(dt: float) -> void:
	for h in station.props.hits:
		match h[0]:
			"pole": audio.play("flex", 0.5 + 0.5 * h[1])
			"sign": audio.play("metal", 0.5 + 0.4 * h[1])
			"net": audio.play("net", 0.5 + 0.5 * h[1]); _puff(0.4)
			"young": audio.play("branch", 0.5 + 0.4 * h[1]); _puff(0.35)
	station.props.hits.clear()
	station.props.frame(dt, skier.pos); forest.frame(dt)

## paquet de neige qui tombe des branches d'un sapin secoué
func _shed(i: int, force: float) -> void:
	if i < 0: return
	if shed == null:
		shed = _make_spray(); shed.one_shot = true; shed.explosiveness = 0.55; shed.amount = 420; shed.lifetime = 1.5
		var m := shed.process_material as ParticleProcessMaterial
		m.spread = 60.0; m.direction = Vector3.DOWN; m.initial_velocity_min = 0.2; m.initial_velocity_max = 1.6; m.gravity = Vector3(0, -7.0, 0); m.scale_max = 1.9
		add_child(shed)
	var h: float = forest.hs[i]; (shed.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(h * 0.16, h * 0.12, h * 0.16)
	shed.global_position = Vector3(forest.xs[i], core.height(forest.xs[i], forest.zs[i]) + minf(h * 0.45, 4.5), forest.zs[i]); shed.amount_ratio = clampf(force, 0.2, 1.0); shed.restart()

var shed: GPUParticles3D
var _vu := 1.0
var _pitch := 0.0
var _lift := 0.0                 # skis posés sur les crêtes : ils ne traversent pas la bosse
func _bump() -> void:
	if skier.crash_t > 0.0: return
	var dv := crowd.bump(skier.pos, skier.vel)
	if dv != Vector3.ZERO: skier.bumped(dv); audio.play("land", 0.6)

func _sync_view(u: float) -> void:
	_vu = u
	if _p0.is_empty() or u >= 1.0 or (_p0[0] as Vector3).distance_to(skier.pos) > 3.0: v_pos = skier.pos; v_yaw = skier.yaw; v_lean = skier.lean; v_flip = skier.flip
	else: v_pos = (_p0[0] as Vector3).lerp(skier.pos, u); v_yaw = lerp_angle(_p0[1], skier.yaw, u); v_lean = lerpf(_p0[2], skier.lean, u); v_flip = lerp_angle(_p0[3], skier.flip, u)

func _update_body(dt: float) -> void:
	var goal := skier.normal
	if not skier.grounded and not skier.riding and skier.speed() > 3.0:                  # en l'air : skis dans le sens du vol
		var vd := skier.vel.normalized()
		goal = (Vector3.UP - vd * vd.y).normalized().slerp(skier.normal, 0.25)
	_up = goal if dt >= 0.99 else _up.slerp(goal, 1.0 - exp(-dt * (18.0 if skier.grounded or skier.riding else 7.0))).normalized()
	_air = move_toward(_air, 0.0 if skier.grounded or skier.riding else 1.0, dt * (4.0 if not skier.riding else 9.0))
	var up := _up
	var yaw := v_yaw - signf(v_lean) * skier.over * 0.24        # en dérapage, les skis se mettent un peu en travers
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var left := up.cross(fwd)
	var b := Basis(left, up, fwd)
	var p := v_pos
	body.global_transform = Transform3D(b, p)
	var ct := lerpf(0.15, 0.36, clampf(skier.speed() / 20.0, 0.0, 1.0)) + skier.carve * 0.28 + maxf(0.0, -skier.compress) * 0.6 + maxf(0.0, skier.compress) * 0.5 + _air * 0.35 + skier.brake * 0.3 + (1.2 * skier.crash_t if skier.rising else 0.0) + skier.wobble * 0.3
	# bosses : les genoux montent sur la crête et se déplient dans le creux, le buste reste calme
	var mog := core.bumpy(p.x, p.z) if skier.grounded and skier.crash_t <= 0.0 else 0.0
	ct += (core.bump(p.x, p.z) - 0.26) * 1.7 * mog
	var w_air := 0.0 if skier.grounded or skier.riding else 1.0
	if skier.riding: ct += 0.30
	var ph := absf(skier.flip) / TAU; var fw := w_air if skier.flip_way != 0 or ph > 0.02 else 0.0; var land := w_air * (1.0 - smoothstep(0.16, 0.46, skier.eta)) if skier.big else 0.0
	var arch := fw * (1.0 - smoothstep(0.05, 0.20, ph)) * (1.0 if skier.flip_way < 0 else 0.35); var grp := fw * smoothstep(0.07, 0.24, ph) * (1.0 - smoothstep(0.66, 0.90, ph)); var open := maxf(land, fw * smoothstep(0.74, 0.94, ph)) * (1.0 - skier.grab)
	var ks := minf(1.0, dt * 14.0)
	body.tr_arch = lerpf(body.tr_arch, arch, ks); body.tr_tuck = lerpf(body.tr_tuck, grp, ks); body.tr_open = lerpf(body.tr_open, open, minf(1.0, dt * 9.0))
	body.tr_spin = lerpf(body.tr_spin, clampf(skier.spin_v / 5.5, -1.0, 1.0) * w_air * (1.0 - 0.7 * land) * (0.35 if fw > 0.0 else 1.0) if skier.big else (-sin(skier.rail_side) if skier.riding else 0.0), minf(1.0, dt * 10.0))
	body.tr_grab = skier.grab; body.tr_kind = skier.grab_kind
	ct += 0.45 * maxf(grp, absf(body.tr_spin) * 0.6) + 0.25 * skier.grab - 0.55 * land - 0.5 * arch * w_air
	_cork = lerpf(_cork, clampf(skier.spin_v / 7.0, -1.0, 1.0) * 0.42 * w_air * smoothstep(0.15, 0.55, skier.eta) if skier.big else 0.0, minf(1.0, dt * 6.0))
	crouch += (clampf(ct, 0.0, 1.0) - crouch) * minf(1.0, dt * (30.0 if mog > 0.2 else (16.0 if skier.compress < -0.15 else 8.0)))
	var pitch := 0.0
	if mog > 0.05:                              # les skis suivent la neige, pas le corps
		var hd := Vector3(fwd.x, 0, fwd.z); var q0 := p - hd * 0.6; var q1 := p + hd * 0.6
		pitch = clampf(atan2(core.height(q1.x, q1.z) - core.height(q0.x, q0.z), 1.2) - asin(clampf(fwd.y, -1.0, 1.0)), -0.45, 0.45)
	_pitch = lerpf(_pitch, pitch, minf(1.0, dt * 25.0)); body.ski_pitch = _pitch
	var lift := 0.0
	if mog > 0.05:
		var hd2 := Vector2(fwd.x, fwd.z).normalized(); var side := Vector2(-hd2.y, hd2.x) * 0.13
		var tan_s := tan(asin(clampf(fwd.y, -1.0, 1.0)) + _pitch)
		for d: float in [-0.7, -0.35, 0.0, 0.35, 0.7, 0.95]:
			for sd: float in [-1.0, 1.0]:
				lift = maxf(lift, core.height(p.x + hd2.x * d + side.x * sd, p.z + hd2.y * d + side.y * sd) - p.y - tan_s * d)
	_lift = lerpf(_lift, minf(lift, 0.3), minf(1.0, dt * 40.0))
	if _lift > 0.002: body.global_position.y += _lift
	if menu.visible and (menu.page == "home" or (menu.page == "options" and menu._from == "home")): body.global_position += up * 0.07      # écran d'accueil : skis entiers sur la neige
	if skier.grounded and skier.doll == null: body.global_position -= up * skier.sink; body.ski_pitch += 0.09 * skier.deep * skier.floaty      # skis dans la poudre, spatules qui ressortent
	var poster := menu.page == "home" or (menu.page == "options" and menu._from == "home")
	if poster: crouch = 0.45
	# poudre accrochée : elle vient avec la neige profonde et les chutes, elle s'envole avec la vitesse
	var got := 0.55 if skier.crash_t > 0.0 else skier.deep * (0.35 + 0.5 * absf(skier.lean)) if skier.grounded else 0.0
	_snowy = move_toward(_snowy, maxf(got, 0.0), dt * (0.9 if got > _snowy else 0.03 + 0.004 * skier.speed())) if dt < 0.99 else 0.0
	body.weather(_snowy, smoothstep(5.0, 28.0, skier.speed()))
	body.pose(crouch, 0.16 if poster else -v_lean + sin(skier.t * 9.0) * 0.30 * skier.wobble, skier.tuck, skier.t, skier.push, skier.brake, skier.plant, skier.plant_side, skier.wobble, _air)
	# salto et rotation désaxée tournent autour du centre du corps, pas des skis
	if skier.doll == null and (absf(v_flip) > 0.001 or absf(_cork) > 0.002 or _air > 0.01):
		var hd3 := Vector3(skier.vel.x, 0, skier.vel.z).normalized() if skier.speed() > 1.0 else Vector3(sin(yaw), 0, cos(yaw))
		var turn := Basis(Vector3.UP.cross(hd3), v_flip) * Basis(hd3, _cork) * Basis(Vector3.UP.cross(hd3), -absf(_cork) * 0.55)
		var c := body.global_transform.basis.y * body.com; var bt := body.global_transform
		body.global_transform = Transform3D(turn * bt.basis, bt.origin + c - turn * c + bt.basis.y * maxf(0.0, 0.92 - body.com) * _air * 0.7)
	if skier.doll != null:            # chute : le corps suit Ragdoll ; relevé : il revient en douceur à la pose debout
		var w := smoothstep(0.0, 0.10, skier.doll.t)
		if skier.rising: w = smoothstep(0.12, 1.0, skier.crash_t / Skier.RISE)
		body.pose_doll(skier.doll, _vu, w, skier.doll.released and not (skier.rising and skier.crash_t < 0.6 * Skier.RISE), dt)

func _update_camera(dt: float, snap: bool) -> void:
	var p := v_pos
	if skier.grounded and cam_mode != 2: p.y -= core.bump(p.x, p.z) * 0.8      # la caméra ne saute pas à chaque bosse
	if menu.page == "home" or (menu.page == "options" and menu._from == "home"):      # affiche : skieur de trois quarts, soleil et vallée derrière lui
		body.set_first_person(false)
		for h in hands: h.visible = false
		var a := deg_to_rad(Mood.M[int(args.get("mood", menu.opts.mood))].az + 34.0); var to := Vector3(sin(a), 0, -cos(a)); var rt := Vector3(-to.z, 0, to.x)
		skier.yaw = atan2(-to.x, -to.z) - 0.75; v_yaw = skier.yaw
		camera.fov = 46.0; camera.position = p - to * 4.4 - rt * 1.15 + Vector3(0, 0.95, 0)
		camera.position.y = maxf(camera.position.y, core.height(camera.position.x, camera.position.z) + 0.5)
		camera.look_at(camera.position + to * 10.0 + Vector3(0, 1.0, 0)); _cam_off = camera.position - p; return
	var head := Vector3(sin(v_yaw), 0, cos(v_yaw))
	var sp := skier.speed()
	var want := head
	if sp > 2.5: want = Vector3(skier.vel.x, 0, skier.vel.z).normalized().lerp(head, 0.3 if skier.grounded else 0.0).normalized()
	cam_dir = want if snap else cam_dir.lerp(want, minf(1.0, dt * 2.5)).normalized()
	cam_dir = cam_dir.normalized()
	var target: Vector3
	var look: Vector3
	body.set_first_person(cam_mode == 2 and skier.crash_t <= 0.0)
	if hands.is_empty():
		for nm in ["g", "d"]:      # les vrais gants, manches et bâtons du skieur (tools/bake_mains.gd)
			var h := MeshInstance3D.new(); h.mesh = load("res://models/main_%s.res" % nm); body.dress_hand(h); h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; camera.add_child(h); hands.append(h)
	for i in 2:                               # deux mains symétriques devant soi : elles vivent avec la vitesse, les virages et l'élan
		var sd := -1.0 if i == 0 else 1.0; var h: Node3D = hands[i]; h.visible = cam_mode == 2 and skier.crash_t <= 0.0
		var bob := sin(skier.t * 9.0 + i * 1.3) * 0.004 * minf(1.0, sp / 12.0)
		h.position = Vector3(sd * (0.36 - 0.10 * skier.tuck) + v_lean * 0.05, -0.31 + bob + sd * v_lean * 0.10 + 0.06 * _air, -0.56 - 0.06 * skier.tuck)
		h.rotation = Vector3(-0.42, PI + sd * 0.20, v_lean * 0.25)
	camera.near = 0.04 if cam_mode == 2 else 0.3
	if cam_mode == 2:
		# aux yeux du skieur : suit la tête (flexion, inclinaison), vibre avec la vitesse
		var eye := body.eye_position()
		var shake := smoothstep(8.0, 30.0, sp) * 0.007 * (1.0 if skier.grounded else 0.0)
		var bb0 := body.global_transform.basis
		if menu.opts.shake: eye += (bb0.y * sin(skier.t * 31.0) + bb0.x * 0.6 * sin(skier.t * 23.0 + 1.0)) * shake
		# regard le long de la pente, un peu vers le bas (spatules en bas de l'écran), roulis modéré dans les virages
		var bb := body.global_transform.basis
		var fwd := bb.z.normalized()
		var upv := bb.y.normalized()
		var tilt := bb.x * (-v_lean * 0.3)
		cam_pos = eye
		camera.position = eye
		var gz := fwd.rotated(Vector3.UP, look_off.x)
		camera.look_at(eye + gz * 10.0 - upv * (5.1 - look_off.y * 9.0), (Vector3.UP * 0.6 * (1.0 - smoothstep(0.0, 0.5, absf(wrapf(v_flip, -PI, PI)))) + upv * 0.4 + tilt).normalized())
		camera.fov = lerpf(camera.fov, 86.0 + minf(8.0, sp * 0.25), 1.0 if snap else minf(1.0, dt * 2.0))
		return
	else:
		var fast := smoothstep(10.0, 26.0, sp)               # plus ça va vite, plus la caméra descend
		var far: Array = [[0.62, 0.70], [0.80, 0.85], [1.0, 1.0]][clampi(int(args.get("camd", menu.opts.get("cam", 0))), 0, 2)]; var dist := ((6.6 - 0.5 * fast) * float(far[0]) if cam_mode == 0 else 16.0) * cam_zoom
		var height := ((4.0 - 1.1 * fast) * float(far[1]) if cam_mode == 0 else 9.6) * cam_zoom
		dist *= 1.0 - 0.26 * _show; height *= 1.0 - 0.55 * _show      # figure : la caméra descend, le skieur se découpe sur le ciel
		var back := cam_dir.rotated(Vector3.UP, look_off.x + 0.42 * _show * smoothstep(0.1, 0.6, skier.eta))
		# un sapin derrière le skieur : la caméra se rapproche au lieu d'entrer dedans
		for q in [1.0, 0.72, 0.48, 0.3]:
			target = p - back * dist * q
			var tr := forest.nearest(target.x, target.z, 3.0)
			var rk := rocks.nearest(target.x, target.z, 6.0)
			var free: bool = (tr.i < 0 or tr.d > 1.2 + forest.hs[tr.i] * 0.13) and (rk.i < 0 or rk.d > rk.rad * 1.5 + 0.6 or height > rocks.hs[rk.i] + 1.0)
			if free and station.hit(Vector2(target.x, target.z), 0.6, p.y + height).is_empty() and rocks.probe(Vector3(target.x, p.y + height, target.z), 0.5) == Vector3.ZERO: break
		# pente raide : la caméra prend de la hauteur et plonge vers le bas, on voit où l'on va tomber
		var gr := (core.height(p.x - back.x * 5.0, p.z - back.z * 5.0) - core.height(p.x + back.x * 22.0, p.z + back.z * 22.0)) / 27.0
		var st := clampf(gr - 0.25, 0.0, 0.7) * (1.0 - 0.7 * _show)
		_steep = st if snap else lerpf(_steep, st, 1.0 - exp(-2.2 * dt))
		height += _steep * 2.6
		target.y = maxf(p.y + height + look_off.y * -3.0, core.height(target.x, target.z) + 1.3)
		look = p + back * 5.0 + Vector3(0, 1.0 + look_off.y * 3.0 - _steep * 6.5, 0)
	var k := 1.0 if snap else minf(1.0, dt * (30.0 if cam_mode == 2 else 6.0))
	k = 1.0 if snap else 1.0 - exp(-6.0 * dt)
	_cam_off = _cam_off.lerp(target - p, k)
	cam_pos = p + _cam_off
	cam_pos.y = maxf(cam_pos.y, core.height(cam_pos.x, cam_pos.z) + 1.2)
	_look_off3 = look - p if snap else _look_off3.lerp(look - p, 1.0 - exp(-10.0 * dt))
	cam_look = p + _look_off3
	camera.position = cam_pos
	camera.look_at(cam_look)
	var sh := smoothstep(21.0, 36.0, sp) * (1.0 if skier.grounded else 0.2)
	if sh > 0.0 and not snap and menu.opts.shake: camera.rotate_object_local(Vector3.RIGHT, sin(skier.t * 47.0) * 0.0022 * sh); camera.rotate_object_local(Vector3.UP, sin(skier.t * 39.0 + 1.0) * 0.0016 * sh)
	camera.fov = lerpf(camera.fov, 62.0 + minf(22.0, sp * 0.62) + _steep * 8.0, 1.0 if snap else minf(1.0, dt * 2.0))

# --------------------------------------------------------------- neige : traces et gerbes
func _make_spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 1600; p.lifetime = 0.62; p.local_coords = false; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 20, 50))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(0.12, 0.03, 0.7)
	m.direction = Vector3(0, 1, 0); m.spread = 15.0
	m.initial_velocity_min = 1.5; m.initial_velocity_max = 5.5
	m.gravity = Vector3(0, -8.5, 0); m.damping_min = 1.0; m.damping_max = 2.5
	m.angle_min = 0.0; m.angle_max = 360.0; m.angular_velocity_min = -400.0; m.angular_velocity_max = 400.0
	m.scale_min = 0.35; m.scale_max = 1.15
	var c := Curve.new(); c.add_point(Vector2(0, 1)); c.add_point(Vector2(0.55, 0.75)); c.add_point(Vector2(1, 0))      # les éclats rétrécissent : rien de flou ni de transparent
	var ct := CurveTexture.new(); ct.curve = c; m.scale_curve = ct
	p.process_material = m
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.022, -0.05, 0), Vector3(0.006, 0.085, 0), Vector3(0.026, -0.035, 0)]); arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var q := ArrayMesh.new(); q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/spray.gdshader"); sm.set_shader_parameter("sun_core", load("res://data/sun_core.png")); q.surface_set_material(0, sm); p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## nuage de poudreuse : quelques dizaines de bouffées qui grandissent et se dissipent
func _make_cloud() -> GPUParticles3D:
	var p := GPUParticles3D.new(); p.amount = 150; p.lifetime = 1.7; p.local_coords = false; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -15, -40), Vector3(80, 35, 80)); p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var m := ParticleProcessMaterial.new(); m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(0.3, 0.05, 0.5)
	m.spread = 22.0; m.gravity = Vector3(0, -0.5, 0); m.damping_min = 2.0; m.damping_max = 4.0; m.scale_min = 0.7; m.scale_max = 1.3
	var c := Curve.new(); c.max_value = 4.0; c.add_point(Vector2(0, 0.6)); c.add_point(Vector2(0.35, 2.1)); c.add_point(Vector2(1, 3.4)); var ct := CurveTexture.new(); ct.curve = c; m.scale_curve = ct
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0.0)); g.set_color(1, Color(1, 1, 1, 0.0)); g.add_point(0.10, Color(1, 1, 1, 0.55)); g.add_point(0.45, Color(1, 1, 1, 0.30)); var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
	p.process_material = m; var arr := []; arr.resize(Mesh.ARRAY_MAX); var v := PackedVector3Array(); var u := PackedVector2Array()      # octogone : un cinquième de surface en moins que le carré, le dessin est rond
	for i in 8:
		for k in [-1, i + 1, i]: var c8 := Vector2.ZERO if k < 0 else Vector2.from_angle((k + 0.5) * TAU / 8.0) * 0.5412; v.append(Vector3(c8.x, c8.y, 0)); u.append(Vector2(0.5 + c8.x, 0.5 - c8.y))
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = u; var q := ArrayMesh.new(); q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/nuage.gdshader"); sm.set_shader_parameter("sun_core", load("res://data/sun_core.png")); q.surface_set_material(0, sm); p.draw_pass_1 = q
	return p

## poudreuse : la neige jaillit du virage par-dessus l'épaule, une étrave s'ouvre devant les tibias, un nuage reste dans l'air
var _clear := 1.0
var _thick := 1.0
func _powder_fx(on: bool, ob: Basis, out: float) -> void:
	var sp := skier.speed(); var e := skier.deep * smoothstep(5.0, 15.0, sp) if on else 0.0
	var turn := clampf(skier.carve * 1.25 + skier.skid * 0.8 + skier.brake * 0.5, 0.0, 1.0)
	plume.emitting = e > 0.05; cloud.emitting = e > 0.05
	if e <= 0.05: return
	plume.amount_ratio = clampf(e * (0.22 + 0.78 * turn), 0.05, 1.0); cloud.amount_ratio = clampf(e * (0.22 + 0.78 * turn), 0.1, 1.0)
	_clear = lerpf(_clear, forest.sunlit(v_pos + Vector3(0, 0.8, 0), sun.global_basis.z), 0.12); (cloud.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("clear_sky", _clear)
	(cloud.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("rider", v_pos + Vector3(0, 0.95, 0))
	_thick = lerpf(_thick, lerpf(0.4, 1.0, smoothstep(0.1, 0.6, turn)), 0.08); (cloud.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("thick", _thick)
	var o := v_pos - ob.x * out * 0.30 + Vector3(0, 0.10, 0)
	plume.global_transform = Transform3D(ob, o + ob.z * 0.25); cloud.global_transform = Transform3D(ob, o - ob.z * (0.7 + 1.6 * (1.0 - turn)) + Vector3(0, 0.25, 0))
	var side := -ob.x * out * (0.5 + 1.1 * turn)
	var pm := plume.process_material as ParticleProcessMaterial
	pm.direction = (side + Vector3(0, 0.95, 0) + skier.vel * 0.035).normalized(); pm.spread = 20.0 + 14.0 * (1.0 - turn)
	pm.initial_velocity_min = 1.0 + sp * 0.10; pm.initial_velocity_max = 3.0 + sp * (0.20 + 0.26 * turn); pm.emission_box_extents = Vector3(0.25, 0.04, 0.55)
	var cm := cloud.process_material as ParticleProcessMaterial
	cm.direction = (side * 0.8 + Vector3(0, 0.55, 0) + skier.vel * 0.05).normalized(); cm.initial_velocity_min = 1.0 + sp * 0.12; cm.initial_velocity_max = 2.0 + sp * 0.28

func _update_snow_fx() -> void:
	var sp := skier.speed()
	var on := skier.grounded and skier.crash_t <= 0.0 and sp > 0.5
	var b := body.global_transform
	if on:
		var side := b.basis.x
		var pts := []
		for s in 2:
			var ski: Node3D = body.skis[s]
			var w := ski.global_transform * Vector3(0, 0, -0.3)
			w.y = core.height(w.x, w.z)
			pts.append(w)
		tracks.add(pts, side, (0.09 + skier.skid * 0.40 + absf(skier.lean) * 0.05) * (1.7 - skier.on_piste * 0.7) + 0.13 * skier.deep, 1.0 - skier.on_piste * 0.15 + 0.45 * skier.deep)
	else:
		tracks.reset(); wake.cut()
	var bank := clampf(skier.carve * 1.25 + skier.skid * 0.8 + skier.brake * 0.5, 0.0, 1.0); var throw := -signf(skier.lean) if absf(skier.lean) > 0.05 else 0.0
	if on: wake.trace(v_pos - b.basis.z.normalized() * 0.5, b.basis.x, skier.deep, bank, throw)
	wake.push(v_pos + b.basis.z.normalized() * 0.1, b.basis.z.normalized(), skier.deep if on and skier.doll == null else 0.0, sp, bank, throw, clampf(get_process_delta_time(), 0.004, 0.05))
	var inten := skier.skid * minf(1.0, sp / 5.0) + skier.carve * 0.35 + (1.0 - skier.on_piste) * minf(1.0, sp / 12.0) * 0.5
	inten += skier.brake * minf(1.0, sp / 7.0) * 0.6
	if skier.crash_t > 0.0 and sp > 2.0: inten = 1.0
	spray.emitting = (on or skier.crash_t > 0.0) and inten > 0.04
	spray.amount_ratio = clampf(inten, 0.05, 1.0)
	# la neige part de la carre du ski extérieur, vers l'extérieur du virage
	var out := signf(skier.lean) if absf(skier.lean) > 0.05 else 0.0
	var ob := Basis(b.basis.x.normalized(), b.basis.y.normalized(), b.basis.z.normalized())
	spray.global_transform = Transform3D(ob, v_pos + ob.x * 0.24 * -out - ob.z * 0.9 + Vector3(0, 0.05, 0))
	var pm := spray.process_material as ParticleProcessMaterial
	pm.direction = (skier.vel * 0.02 - ob.x * out * 1.4 + Vector3(0, 0.55, 0)).normalized()
	pm.initial_velocity_max = 2.5 + sp * 0.16 * (0.5 + skier.skid)
	pm.emission_box_extents = Vector3(0.12 if out != 0.0 else 0.3, 0.03, 0.45)
	_powder_fx(on, ob, out)

# --------------------------------------------------------------- interface
## fines paillettes de neige dans l'air : donnent la vitesse
func _make_flakes() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 700; p.lifetime = 1.2; p.local_coords = false; p.preprocess = 1.0
	p.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(16, 7, 16)
	m.gravity = Vector3(0.4, -0.5, 0.2); m.initial_velocity_max = 0.6; m.spread = 180.0; m.scale_min = 0.5; m.scale_max = 1.3
	var a := Gradient.new(); a.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0]); a.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new(); gt.gradient = a; m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new(); q.size = Vector2.ONE
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/flake.gdshader"); q.material = sm
	p.draw_pass_1 = q; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _label(size: int, col := Color(1, 1, 1), f: Font = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_override("font", f if f else font)
	l.add_theme_color_override("font_shadow_color", Color(0.02, 0.06, 0.12, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0); l.add_theme_constant_override("shadow_offset_y", 2); l.add_theme_constant_override("shadow_outline_size", 6)
	return l

func _panel(col: Color, mx := 22, my := 8) -> PanelContainer:
	var p := PanelContainer.new(); var sb := StyleBoxFlat.new()
	sb.bg_color = col; sb.set_corner_radius_all(8); sb.content_margin_left = mx; sb.content_margin_right = mx; sb.content_margin_top = my; sb.content_margin_bottom = my
	p.add_theme_stylebox_override("panel", sb); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _place(c: Control, preset: int, off: Vector2) -> void:
	ui.add_child(c)
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	c.offset_left += off.x; c.offset_right += off.x; c.offset_top += off.y; c.offset_bottom += off.y
	if preset in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER, Control.PRESET_CENTER_BOTTOM]: c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_BOTTOM_RIGHT, Control.PRESET_TOP_RIGHT]: c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]: c.grow_vertical = Control.GROW_DIRECTION_BEGIN

func _build_ui() -> void:
	var cl := CanvasLayer.new(); add_child(cl)
	ui = Control.new(); ui.set_anchors_preset(Control.PRESET_FULL_RECT); ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(ui)
	# vitesse et altitude
	var pv := _panel(Color(GameMenu.INK, 0.72), 26, 4)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", -14); pv.add_child(vb)
	hud_speed = _label(92, Color.WHITE, font_bold); hud_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hud_speed.custom_minimum_size.x = 190; vb.add_child(hud_speed)
	hud_alt = _label(28, Color(1, 1, 1, 0.8)); hud_alt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hud_alt.custom_minimum_size.y = 44; vb.add_child(hud_alt)
	hud_speed.text = "0"; hud_alt.text = "km/h"
	_place(pv, Control.PRESET_BOTTOM_RIGHT, Vector2(-36, -36))
	# piste : pastille de sa couleur
	hud_badge = _panel(Color(0.1, 0.3, 0.8), 24, 5)
	hud_piste = _label(34, Color.WHITE, font_bold); hud_badge.add_child(hud_piste)
	_place(hud_badge, Control.PRESET_CENTER_TOP, Vector2(0, 28))
	hud_msg = _label(46, Color.WHITE, font_bold); hud_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mb := StyleBoxFlat.new(); mb.bg_color = Color(GameMenu.INK, 0.66); mb.set_corner_radius_all(8); mb.content_margin_left = 26; mb.content_margin_right = 26; mb.content_margin_top = 4; mb.content_margin_bottom = 6; hud_msg.add_theme_stylebox_override("normal", mb); _place(hud_msg, Control.PRESET_CENTER_TOP, Vector2(0, 150))
	# slalom
	hud_panel = _panel(Color(GameMenu.INK, 0.72), 20, 14); hud_panel.custom_minimum_size = Vector2(330, 0); hud_panel.visible = false; _place(hud_panel, Control.PRESET_TOP_RIGHT, Vector2(-36, 28)); hud_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", 0); hud_panel.add_child(hv)
	hud_title = _label(30, Color.WHITE, font_bold); hud_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hud_title.size_flags_horizontal = Control.SIZE_SHRINK_END; hv.add_child(hud_title)
	var tb := StyleBoxFlat.new(); tb.set_corner_radius_all(4); tb.content_margin_left = 12; tb.content_margin_right = 12; hud_title.add_theme_stylebox_override("normal", tb)
	hud_time = _label(84, Color.WHITE, font_bold); hud_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hv.add_child(hud_time)
	hud_bar = ProgressBar.new(); hud_bar.show_percentage = false; hud_bar.max_value = 1.0; hud_bar.step = 0.002; hud_bar.custom_minimum_size = Vector2(0, 7); hv.add_child(hud_bar)
	for e in [["background", Color(1, 1, 1, 0.18)], ["fill", Color(1, 1, 1, 0.92)]]:
		var bb := StyleBoxFlat.new(); bb.bg_color = e[1]; bb.set_corner_radius_all(3); hud_bar.add_theme_stylebox_override(e[0], bb)
	hud_info = _label(28, Color(1, 1, 1, 0.92)); hud_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hv.add_child(hud_info)
	hud_fps = _label(26, Color(0.75, 1.0, 0.7)); _place(hud_fps, Control.PRESET_TOP_LEFT, Vector2(24, 16))
	# découvertes : une ligne en bas, au milieu
	hud_find = _panel(Color(GameMenu.INK, 0.74), 24, 7); _place(hud_find, Control.PRESET_CENTER_BOTTOM, Vector2(0, -118)); hud_find.visible = false
	hud_found = _label(30, Color.WHITE, font_bold); hud_found.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hud_find.add_child(hud_found)
	# rappel des commandes, seulement au début
	hud = _panel(Color(GameMenu.INK, 0.66), 18, 5)
	var hl := _label(26, Color(1, 1, 1, 0.95)); hl.text = "←→ tourner    ↑ schuss    ↓ freiner    Espace sauter    C caméra    R recommencer    T revenir sur la piste    M plan    Échap menu\nEn l'air :   ←→ rotation    ↓ backflip    ↑ frontflip    Espace grab"; hud.add_child(hl)
	_place(hud, Control.PRESET_BOTTOM_LEFT, Vector2(306, -40))
	var maptex: Texture2D = load("res://data/map.jpg")
	for i in glades.size():
		var l: PackedVector2Array = glades[i]
		var dir := l[1] - l[0]; lifts.append({"name": "Forêt %d" % (i + 1), "top": l[0], "bottom": l[-1], "line": l, "yaw": atan2(dir.x, dir.y)})
	mini_map = MapView.new(maptex, lifts, true); mini_map.mid = Vector2(core.cx, core.cz)
	mini_map.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); mini_map.offset_left = 36; mini_map.offset_right = 276; mini_map.offset_top = -276; mini_map.offset_bottom = -36
	mini_map.mpp = 2.2
	ui.add_child(mini_map)
	map_view = MapView.new(maptex, lifts, false); map_view.mid = mini_map.mid
	map_view.font = font
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT); map_view.visible = false
	map_view.teleport.connect(_spawn_at_lift); map_view.teleport_at.connect(_spawn_at); map_view.info = _map_info
	for l in chrono.lines:
		if not l.has("glade"): map_view.races.append({"at": l.a[0], "col": DIFF.get(l.diff, ["", Color.GRAY])[1], "line": l})
	map_view.wild = wild_lines(); mini_map.wild = map_view.wild; map_view.chrono = chrono; map_view.race.connect(_start_race)
	map_view.closed.connect(func(): _toggle_map(false))
	ui.add_child(map_view)
	menu = GameMenu.new(font, font_bold); menu.action.connect(_menu); ui.add_child(menu)
	slalom.finished.connect(func(r):
		var t := ""; var g := Slalom.next_goal(r.time, r.missed)
		if r.medal != "": t = "Médaille d'or !" if r.medal == "OR" else "Médaille d'argent" if r.medal == "ARGENT" else "Médaille de bronze"
		elif r.missed > Slalom.MAX_MISSED: t = "Pas de médaille : %d portes manquées" % r.missed
		if r.record: t += ("\n" if t != "" else "") + ("Nouveau record !" if r.old > 0.0 else "Premier temps enregistré")
		else: t += ("\n" if t != "" else "") + "Record  " + GameMenu.fmt(r.best)
		if g != "": t += "\n" + g
		_slalom_end = {"title": "Slalom  ·  Cachette  ·  arrivée", "time": r.time, "info": t + "\nR : recommencer", "k": 1.0, "diff": "intermediate", "hot": 1 if r.record or r.medal != "" else 0}; _slalom_t = 14.0)
	_fade = ColorRect.new(); _fade.color = Color(0.93, 0.95, 0.98, 0.0); _fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; _fade.set_anchors_preset(Control.PRESET_FULL_RECT); ui.add_child(_fade)
	map_view.places = monde.places; map_view.found = monde.found; mini_map.places = monde.places; mini_map.found = monde.found; menu.carnet = _carnet
	flakes = _make_flakes(); add_child(flakes)
	_apply_options()

## à l'ombre d'une montagne trop lointaine pour la carte d'ombres : un écran invisible, entre le soleil et le skieur, lui coupe la lumière
var _screen: MeshInstance3D
var _shade_t := 0.0
var _shade_k := 0.0
var _shaded := false
func _shade(dt: float) -> void:
	_shade_t -= dt; var d := sun.global_basis.z.normalized()
	if _shade_t <= 0.0:
		_shade_t = 0.2; _shaded = false; var r := 25.0
		while r < 5000.0 and not _shaded:
			var p := v_pos + d * r; _shaded = _ground(p.x, p.z) > p.y + 1.5 + r * 0.004; r *= 1.16
	_shade_k = move_toward(_shade_k, 1.0 if _shaded else 0.0, dt * 1.6)
	if _screen == null:
		_screen = MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(7, 7, 0.1); _screen.mesh = b; _screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; add_child(_screen)
	_screen.visible = _shade_k > 0.0
	if _screen.visible: _screen.global_basis = sun.global_basis; _screen.global_position = v_pos + d * 9.0 + sun.global_basis.x * 7.5 * (1.0 - _shade_k)

## ligne de découverte, en bas de l'écran ; une nouvelle remplace la précédente
var hud_find: PanelContainer
var hud_found: Label
var _find_t := 0.0
func _tell(t: String, dur := 4.0, col := Color.WHITE) -> void:
	hud_found.text = t; hud_found.modulate = col; _find_t = dur; hud_find.size = Vector2.ZERO; hud_find.reset_size()
const SORT := {"sommet": "Sommet", "col": "Col", "village": "Village", "restaurant": "Restaurant", "trouvaille": "Trouvaille", "secret": "Secret", "lieu": "Lieu"}
func _found(l: Dictionary, n: int, total: int) -> void:
	audio.play("find", 0.55); var s := monde.total_places(l.s); map_view.queue_redraw(); mini_map.queue_redraw()
	_tell("%s découvert   ·   %s   ·   %s" % [SORT[l.k], l.n, "secteur %s complet !" % l.s if s.x == s.y else "%d / %d" % [n, total]] if l.k != "trouvaille" else "%s   ·   %s" % [l.n, "secteur %s complet !" % l.s if s.x == s.y else "%d / %d" % [n, total]], 5.0)
func _star(n: int, total: int, row: int) -> void:
	audio.play("star", 0.5, pow(1.0595, [0, 2, 4, 7, 9, 12, 14, 16][mini(row - 1, 7)])); feats.style += 10 * mini(row, 8)
	var t := "%d étoile%s sur %d" % [n, "s" if n > 1 else "", total] + ("   ·   %d à la suite" % row if row > 1 else "")
	for i in Monde.WEAR.size(): if Monde.WEAR[i][1] == n and n > 0: t = "%d étoiles : tenue « %s » débloquée   (Échap, Réglages)" % [n, Monde.WEAR[i][0]]; _tell(t, 7.0, Color(1.0, 0.84, 0.45)); return
	_tell(t, 2.6, Color(1.0, 0.88, 0.58))

## remontée la plus proche, quand on s'arrête à son départ
var _at_lift := -1
func _lift_here() -> void:
	_at_lift = -1; var p := Vector2(skier.pos.x, skier.pos.z); var bd := 34.0
	if slalom.state != "off" or skier.speed() > 7.0 or skier.crash_t > 0.0: return
	for i in lifts.size():
		if lifts[i].has("line"): continue
		var d: float = p.distance_to(lifts[i].bottom)
		if d < bd: bd = d; _at_lift = i
	if _at_lift >= 0: _tell("E : prendre la remontée   ·   %s   ·   %d m" % [lifts[_at_lift].name, core.height(lifts[_at_lift].top.x, lifts[_at_lift].top.y)], 0.3)
func _ride() -> void:
	if _at_lift < 0 or _fade.color.a > 0.0: return
	var i := _at_lift; var tw := create_tween(); audio.play("go", 0.2)
	tw.tween_property(_fade, "color:a", 1.0, 0.35); tw.tween_callback(func(): _spawn_at_lift(i)); tw.tween_interval(0.12); tw.tween_property(_fade, "color:a", 0.0, 0.55)
var _fade: ColorRect

func _open_pause() -> void:
	menu.open("pause", {"slalom": slalom.state != "off", "start": home_spot[3], "feats": _feats()})

func _first_spot() -> Array: return [spawn, spawn_yaw, "Belvédère, puis Cachette… ou la Mont-Blanc", "départ Belvédère"]

func _menu(id: String) -> void:
	match id:
		"resume": menu.close(); skier._need_release = true
		"free": menu.close(); slalom.stop(); _restart()
		"arc1600": menu.close(); slalom.stop(); home_spot = _first_spot(); _restart()
		"aiguille":
			menu.close(); slalom.stop()
			for l in chrono.lines: if l.name == "Aiguille Rouge": _start_race(l); break
		"slalom": menu.close(); _start_slalom()
		"restart": menu.close(); _restart()
		"map": menu.close(); _toggle_map(true)
		"options": menu.stars = monde.total_stars().x; menu.open("options")
		"carnet": menu.open("carnet")
		"bench": slalom.stop(); menu.close(); bench.skier = skier; _first_run = false; _hint_t = 0.0; bench.start()
		"copy": DisplayServer.clipboard_set(menu.result); _message("Copié", 1.0)
		"back": menu.open("options") if menu.page == "bench" else menu.open(menu._from, {"start": home_spot[3], "slalom": slalom.state != "off", "best": slalom.best.get("time", 0.0)})
		"apply": _apply_options()
		"home": slalom.stop(); _restart(true); menu.open("home", {"best": slalom.best.get("time", 0.0)})
		"quit": get_tree().quit()

func _start_slalom() -> void:
	station.props.reset()
	slalom.begin(); _hint_t = 0.0; chrono.visible = false; crowd.quiet = true
	skier.place(slalom.start_pos.x, slalom.start_pos.z, slalom.start_yaw)
	_snap_view(); tracks.reset(); wake.cut(); _msg_t = 0.0; hud_msg.text = ""

## téléportation : corps et caméra replacés d'un coup
func _snap_view() -> void:
	_p0 = []; _sync_view(1.0)
	_update_body(1.0)
	_update_camera(1.0, true)

## le panneau du chrono garde son bord droit quand le texte change de longueur
func _fit_panel() -> void: hud_panel.offset_left = -36.0; hud_panel.offset_right = -36.0; hud_panel.offset_top = 28.0; hud_panel.offset_bottom = 28.0

var _slalom_end := {}                  # résultat du slalom, affiché dans le panneau pendant qu'on continue à skier
var _slalom_t := 0.0
var _steer := 0.0
var _hint_t := 8.0
var _first_run := true
## clavier : la direction monte en 0,25 s (carving au lieu d'un dérapage brutal) ; stick : direct
func _steer_axis(dt: float) -> float:
	var want := Input.get_axis("left", "right")
	# vite, la flèche seule taille le virage ; avec ↓ en plus, appui à fond : dérapage
	want *= lerpf(1.0, 0.7, smoothstep(11.0, 15.0, skier.speed()) * (1.0 - Input.get_action_strength("brake"))) if skier.grounded else 1.0
	var sens := float(menu.opts.sens)
	var rate := sens * (7.0 if want == 0.0 else (9.0 if _steer * want < 0.0 else 4.0))
	_steer = move_toward(_steer, want, rate * dt)
	return _steer

func _toggle_map(on: bool) -> void:
	map_view.visible = on
	if not on and run.is_empty() and slalom.state == "off" and not args.has("plan"): _restart()
	skier._need_release = true
	if on:
		map_view.center = Vector2(skier.pos.x, skier.pos.z)
		map_view.mpp = 14.0 if not _map_seen else 3.2; _map_seen = true      # la première fois, tout le domaine
		map_view.player = skier.pos; map_view.player_yaw = skier.yaw
		map_view.queue_redraw()

func _message(t: String, dur: float) -> void:
	hud_msg.text = t
	_msg_t = dur

func _restart(quiet := false) -> void:
	if slalom.state != "off": _start_slalom(); return
	if not quiet and not chrono.live.is_empty(): _start_race(chrono.live[-1].line); return      # R en pleine course, ou juste après l'arrivée : on refait la même piste
	if not quiet and not chrono.retry.is_empty(): _start_race(chrono.retry); return
	_hint_t = 0.0
	if quiet: _depart(home_spot[0], home_spot[1]); _msg_t = 0.0; hud_msg.text = ""; return
	_depart(home_spot[0], home_spot[1])
	_message("D" + String(home_spot[3]).substr(1), 4.0)

## départ juste au-dessus de la ligne d'une piste chronométrée
func _start_race(l: Dictionary) -> void:
	var k: int = maxi(0, l.s0 - 4); var d: Vector2 = l.p[k + 1] - l.p[k]; slalom.stop(); run = {"on": false}
	if map_view.visible: _toggle_map(false)
	home_spot = [Vector3(l.p[k].x, 0, l.p[k].y), atan2(d.x, d.y), "Piste " + l.name, "départ " + l.name]
	_depart(home_spot[0], home_spot[1]); _message("Départ " + l.name + "\n" + chrono.goals(l), 4.0)

func _depart(p: Vector3, yaw: float) -> void:
	station.props.reset()
	skier.place(p.x, p.z, yaw)
	if slalom.state == "off": skier.vel = Vector3(sin(yaw), 0.0, cos(yaw)) * 5.0      # déjà un peu lancé : pas de départ à l'arrêt
	_snap_view(); tracks.reset(); wake.cut()
	_style = {"last": "", "n": 0}; _park.on = false
	run = {"time": 0.0, "vmax": 0.0, "dist": 0.0, "top": skier.pos.y, "jumps": 0, "best_jump": 0.0, "falls": 0, "on": true, "last": skier.pos}
	chrono.reset(); chrono.visible = slalom.state == "off"; crowd.quiet = slalom.state != "off"

func _spawn_at_lift(i: int) -> void:
	var top: Vector2 = lifts[i].top
	var st: Array = [parc.at(20.0), parc.yaw_at(20.0)] if lifts[i].name == "Snow Park" else [Vector3(top.x, 0, top.y), lifts[i].yaw] if lifts[i].has("yaw") else _start_near(top, str(lifts[i].name))
	home_spot = [st[0], st[1], "Sommet : " + str(lifts[i].name), "départ " + str(lifts[i].name)]      # le troisième sert de clé aux records
	slalom.stop(); _toggle_map(false)
	_depart(st[0], st[1])
	_message("D" + String(home_spot[3]).substr(1), 3.0)

## ce que la carte dit du point visé
func _map_info(w: Vector2) -> String:
	if not core.inside(w.x, w.y, EDGE): return "Hors du terrain : départ au plus près"
	var a := _piste_at(w.x, w.y)
	return "%s   %d m   pente %d°" % [str(a[2]) if a.size() > 0 and str(a[2]) != "" and mask.piste(w.x, w.y) > 0.3 else "Hors-piste", core.height(w.x, w.y), rad_to_deg(acos(clampf(core.normal(w.x, w.y, 6.0).y, -1.0, 1.0)))]

## départ libre : le point dégagé le plus proche du clic, face à la descente
const EDGE := 100.0
func _spawn_at(w: Vector2) -> void:
	var lim := core.half - EDGE - 1.0; var cc := Vector2(core.cx, core.cz); w = w.clamp(cc - Vector2(lim, lim), cc + Vector2(lim, lim))
	var at := w; var found := false; var yaw := 0.0; var sc := -1e9; var tried := 0
	for i in 4000:                         # spirale : du clic vers l'extérieur, jusqu'à 95 m
		var c := w + Vector2.from_angle(i * 2.39996) * 1.5 * sqrt(float(i))
		if (i > 0 and i % 4 != 0 and found) or not _is_free(c, 2.6): continue
		var g := _way_down(c)
		if not found or g[1] > sc + 0.05: at = c; yaw = g[0]; sc = g[1]; found = true      # une place d'où ça ne descend pas : on regarde un peu plus loin
		tried += 1
		if sc > 0.15 or tried > 24: break
	if not found: _message("Pas de place pour partir ici", 2.5); _toggle_map(false); return
	var a := _piste_at(at.x, at.y)
	var nm := str(a[2]) if a.size() > 0 and str(a[2]) != "" and mask.piste(at.x, at.y) > 0.3 else "hors-piste"
	home_spot = [Vector3(at.x, 0, at.y), yaw, "Point %d,%d" % [roundi(at.x), roundi(at.y)], "départ " + nm]
	slalom.stop(); run = {"on": false}; _toggle_map(false)
	_depart(home_spot[0], yaw); _message("Départ " + nm, 3.0)

## la place est-elle libre pour un skieur ? (terrain, arbres, rochers, falaises, bâtiments, remontées)
func _is_free(c: Vector2, r: float) -> bool:
	if not core.inside(c.x, c.y, EDGE) or mask.building(c.x, c.y) > 0.1 or core.normal(c.x, c.y, 3.0).y < 0.66: return false
	var y := core.height(c.x, c.y); var t := forest.nearest(c.x, c.y, r + 1.5); var k := rocks.nearest(c.x, c.y, r + 1.0)
	for q in [Vector2(1.6, 0), Vector2(-1.6, 0), Vector2(0, 1.6), Vector2(0, -1.6)]:      # pas collé à une paroi
		if solids.ground(c.x + q.x, c.y + q.y, y + 6.0)[0] > core.height(c.x + q.x, c.y + q.y) + 0.5: return false
	return (t.i < 0 or t.d - t.rad > r - 1.0) and (k.i < 0 or k.d - k.rad > r - 1.0) and solids.ground(c.x, c.y, y + 3.0)[0] < y + 0.3 and solids.wall(c, 1.2, y + 0.3, y + 2.0).is_empty() and station.hit(c, r, y + 1.0).is_empty()

## [cap, qualité] du départ : le long de la piste, sinon la pente ; dégagé sur 25 m, sans creux ni remontée
func _way_down(c: Vector2) -> Array:
	var y := core.height(c.x, c.y); var a := _piste_at(c.x, c.y); var best := 0.0; var bs := -1e9; var along := Vector2.ZERO
	if a.size() > 0 and mask.piste(c.x, c.y) > 0.3:
		along = (a[1] - a[0]).normalized()
		if core.height(a[0].x, a[0].y) < core.height(a[1].x, a[1].y): along = -along
	for i in 48:
		var d := Vector2.from_angle(i * TAU / 48.0); var sc := d.dot(along) * 1.5; var last := y
		for q in [3.0, 7.0, 12.0, 18.0, 25.0, 35.0]:
			var g := core.height(c.x + d.x * q, c.y + d.y * q); sc -= maxf(0.0, g - last) * 3.0; last = g
		sc += clampf((y - last) / 35.0, -1.0, 1.0) * 2.0
		for q in [5.0, 10.0, 15.0, 20.0, 25.0]:
			var p: Vector2 = c + d * float(q)
			if not core.inside(p.x, p.y, EDGE) or not _is_free(p, 1.6): sc -= 0.8 * (1.0 - q / 35.0)
		if sc > bs: bs = sc; best = atan2(d.x, d.y)
	return [best, bs]

## T : remis debout sur la piste la plus proche, sans perdre sa descente
func _replace_here(margin := 60.0) -> void:
	var q := Vector2(skier.pos.x, skier.pos.z)
	var bd := 1e9; var at := q; var dir := Vector2(sin(skier.yaw), cos(skier.yaw))
	for p in features["pistes"]:
		if p.get("area", false): continue
		var pts: Array = p["pts"]
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1]); var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			var c := Geometry2D.get_closest_point_to_segment(q, a, b)
			if c.distance_to(q) < bd and core.inside(c.x, c.y, margin) and a.distance_to(b) > 0.1:
				bd = c.distance_to(q); at = c
				dir = (b - a).normalized() * (1.0 if core.height(a.x, a.y) >= core.height(b.x, b.y) else -1.0)
	skier.place(at.x, at.y, atan2(dir.x, dir.y)); _snap_view(); tracks.reset(); wake.cut()
	if not run.is_empty(): run.last = skier.pos

## pistes qui descendent hors du terrain : une ligne de filets les ferme, au lieu d'un mur invisible
func _closures() -> void:
	var done := []; var m := Skier.EDGE + 8.0
	for p in features["pistes"]:
		if p.get("area", false): continue
		for i in p["pts"].size() - 1:
			var a := Vector2(p["pts"][i][0], p["pts"][i][1]); var b := Vector2(p["pts"][i + 1][0], p["pts"][i + 1][1])
			if core.inside(a.x, a.y, m) == core.inside(b.x, b.y, m): continue
			var o := b if core.inside(a.x, a.y, m) else a; var q := a if o == b else b
			for n in 12:                       # point exact où la piste franchit la limite
				var c := (o + q) * 0.5
				if core.inside(c.x, c.y, m): q = c
				else: o = c
			var qc := q - Vector2(core.cx, core.cz); var e := Vector2(signf(qc.x), 0) if absf(qc.x) > absf(qc.y) else Vector2(0, signf(qc.y)); var side := Vector2(-e.y, e.x)
			if done.any(func(d): return d.distance_to(q) < 30.0): continue
			done.append(q); var nets := []
			for sd: float in [-1.0, 1.0]:
				var k := 0 if sd > 0.0 else 1
				while k < 9 and (k < 3 or mask.piste(q.x + side.x * sd * k * 6.0, q.y + side.y * sd * k * 6.0) > 0.2):
					var c := q + side * sd * k * 6.0; k += 1
					if core.inside(c.x, c.y, Skier.EDGE): nets.append([Transform3D(Basis(Vector3.UP, atan2(e.x, e.y)), Vector3(c.x, core.height(c.x, c.y), c.y)), Color.WHITE])
			if nets.size() > 0: station._many("Filet", nets, 900.0, self)      # un groupe par piste : la distance d'affichage se mesure au centre du groupe

var _edge_t := 0.0
## bord du terrain : prévient, puis ramène au départ au lieu de laisser le skieur coincé
func _edge(dt: float) -> void:
	var p := skier.pos - Vector3(core.cx, 0, core.cz); var m := maxf(absf(p.x), absf(p.z)); var end := core.half - Skier.EDGE
	if m > end - 14.0 and (skier.speed() < 3.0 or m > end - 1.0): _edge_t += dt
	else: _edge_t = maxf(0.0, _edge_t - dt * 2.0)
	var out := skier.vel.x * signf(p.x) if absf(p.x) > absf(p.z) else skier.vel.z * signf(p.z)
	if _edge_t > 0.25 or (m > end - 90.0 and out > 4.0 and m + out * 4.0 > end): _message("Fin du domaine", 0.6)
	if _edge_t > 1.8: _edge_t = 0.0; _replace_here(150.0); _message("Fin du domaine : te revoilà sur la piste   (M : plan)", 3.5)

var _slow_t := 0.0
func _track_run(dt: float) -> void:
	if run.is_empty() or slalom.state != "off": return
	run.time += dt; run.vmax = maxf(run.vmax, skier.speed() * 3.6)
	var stepd := skier.pos.distance_to(run.last)
	if stepd < 10.0: run.dist += stepd
	run.last = skier.pos
	chrono.step(dt, skier, run); _brush_end(dt); monde.step(dt, skier.pos); _lift_here(); _park_step(dt)

## passage dans le snowpark : les points des figures s'additionnent de l'entrée à la sortie, record gardé
var _park := {"on": false, "pts": 0, "n": 0, "out": 0.0}
const PARK := "user://snowpark.json"
var _park_hint := false          # rappel des touches, une fois par partie
func _park_step(dt: float) -> void:
	var s := parc.where(Vector2(skier.pos.x, skier.pos.z)).x
	if not _park.on:
		if s > 60.0 and s < 170.0: _park = {"on": true, "pts": 0, "n": 0, "out": 0.0}
		if _park.on and not _park_hint: _park_hint = true; _message("Rails et box :  ←→ en travers   Espace sauter", 4.0)
		return
	_park.out = _park.out + dt if s < 0.0 or s > 690.0 else 0.0
	if _park.out < 1.6: return
	_park.on = false
	if _park.n == 0: return
	var old := 0
	if FileAccess.file_exists(PARK):
		var j = JSON.parse_string(FileAccess.get_file_as_string(PARK))
		if j is Dictionary: old = int(j.get("record", 0))
	var rec: bool = _park.pts > old
	if rec and not (args.has("sim") or args.has("shot")):
		var fl := FileAccess.open(PARK, FileAccess.WRITE)
		if fl: fl.store_string(JSON.stringify({"record": _park.pts}))
	_message("Snowpark  ·  %d figure%s  ·  %d points\n%s" % [_park.n, "s" if _park.n > 1 else "", _park.pts, "nouveau record" if rec else "record %d" % old], 4.0)
	if rec: audio.play("medal", 0.35)
	_slow_t = _slow_t + dt if skier.speed() < 1.5 and skier.crash_t <= 0.0 else 0.0
	if _slow_t > 4.0 and _slow_t < 9.0 and _msg_t <= 0.0: _message("T : revenir sur la piste", 0.4)
	for n in chrono.sounds: audio.play(n, 0.45)
	chrono.sounds.clear()

## nuage d'éclats : choc, réception, jeune sapin traversé
func _puff(force: float) -> void:
	burst.global_position = v_pos + Vector3(0, 0.25, 0)
	(burst.process_material as ParticleProcessMaterial).direction = (skier.vel * 0.12 + Vector3.UP).normalized()
	burst.amount_ratio = force; burst.restart()

## sapins frôlés à la suite : la série monte tant qu'on enchaîne en moins de 3 s ; une chute la perd
var _brush := [0, 0.0]
func _near() -> void:
	if slalom.state != "off": return
	_brush[0] += 1; _brush[1] = 3.0; audio.play("whoosh", minf(0.6, 0.25 + 0.04 * _brush[0]))
	if _brush[0] >= 3: _message("%d sapins frôlés" % _brush[0], 0.8)

func _brush_end(dt: float) -> void:
	if _brush[0] == 0: return
	_brush[1] -= dt
	if _brush[1] > 0.0: return
	var n: int = _brush[0]; _brush = [0, 0.0]
	if n < 3: return
	var pts := 10 * n * (n + 1) / 2; feats.style += pts; feats.near = maxi(feats.near, n); _message("%d sapins frôlés   +%d" % [n, pts], 1.8)

## progression par secteur, pour la page « Carnet » du menu
func _carnet() -> Array:
	var o := []
	for s in ["Arc 1600", "Arc 1800", "Vallandry – Peisey", "Arc 2000", "Aiguille Rouge", "Villaroger"]: o.append([s, monde.total_places(s), monde.total_stars(s)])
	o.append(["Tout le domaine", monde.total_places(), monde.total_stars()]); return o

## exploits depuis le lancement du jeu, montrés dans le menu Échap
var feats := {"style": 0, "jump": 0.0, "pts": 0, "trick": "", "near": 0}
func _feats() -> String:
	var g := {"or": 0, "argent": 0, "bronze": 0}; var n := 0
	for l in chrono.lines:
		if not chrono.best.has(l.name): continue
		var md := chrono.medal(l.name, chrono.best[l.name].time); n += 1
		if md != "": g[md] += 1
	var t := "Parcours chronométrés : %d / %d     or %d   argent %d   bronze %d" % [n, chrono.lines.size(), g.or, g.argent, g.bronze]
	var e := PackedStringArray()
	if feats.style > 0: e.append("%d points de style" % feats.style)
	if feats.jump > 5.0: e.append("plus long saut %d m" % roundi(feats.jump))
	if feats.trick != "": e.append("%s +%d" % [feats.trick, feats.pts])
	if feats.near > 0: e.append("%d sapins frôlés à la suite" % feats.near)
	return t + ("\n" + "\n".join(e) if e.size() else "")

var lips := PackedVector2Array()          # lèvres des tremplins et des sauts naturels
func _jumped(j: Dictionary) -> void:
	feats.jump = maxf(feats.jump, j.d)
	if not run.is_empty(): run.jumps += 1; run.best_jump = maxf(run.best_jump, j.d)
	if slalom.state != "off": return
	var k: Dictionary = j.trick
	if k.pts == 0:
		if j.d > 12.0: _message("%d m%s" % [roundi(j.d), "   belle réception" if j.clean else ""], 1.4)
		return
	var pts: int = k.pts + roundi(j.d) * 5
	if j.clean: pts = roundi(pts * 1.25)
	for q in lips: if q.distance_squared_to(Vector2(skier.takeoff.x, skier.takeoff.z)) < 64.0: pts *= 2; break      # lancé d'un tremplin : le vrai spot paie double
	_score(k.name, pts, "  posé !" if j.clean else "")

## points d'une figure ou d'un rail
func _score(nm: String, p: int, more := "") -> void:
	_style.n = _style.n + 1 if _style.last == nm else 0; _style.last = nm
	var pts := roundi(p / (1.0 + 0.5 * _style.n) / 10.0) * 10                   # toujours la même figure rapporte de moins en moins
	feats.style += pts
	if pts > feats.pts: feats.pts = pts; feats.trick = nm
	if _park.on: _park.pts += pts; _park.n += 1
	if not run.is_empty():
		run.style = run.get("style", 0) + pts
		if pts > int(run.get("best_pts", 0)): run.best_pts = pts; run.best_trick = nm
	_message("%s%s   +%d" % [nm, more, pts], 2.4)
	if pts >= 500: audio.play("gate", 0.35)

## un rail ou un box vient d'être quitté
func _railed(j: Dictionary) -> void:
	if slalom.state != "off": return
	_score(j.name, j.pts)

func wild_lines() -> Array: return chrono.lines.filter(func(l): return l.has("free"))
const DIFF := {"novice": ["verte", Color(0.13, 0.64, 0.29)], "easy": ["bleue", Color(0.12, 0.44, 0.88)], "intermediate": ["rouge", Color(0.85, 0.15, 0.17)],
	"advanced": ["noire", Color(0.1, 0.1, 0.1)], "expert": ["noire", Color(0.1, 0.1, 0.1)], "freeride": ["itinéraire", Color(0.94, 0.54, 0.11)], "park": ["snowpark", Color(0.42, 0.18, 0.72)]}

func _index_pistes() -> void:
	for p in features["pistes"]:
		if p.get("area", false) or str(p["name"]) == "": continue
		var pts: Array = p["pts"]
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			for q in [a, (a + b) / 2.0, b]:
				var key := Vector2i(floori(q.x / 32.0), floori(q.y / 32.0))
				if not _piste_grid.has(key): _piste_grid[key] = []
				_piste_grid[key].append([a, b, p["name"], p["diff"]])

func _piste_at(x: float, z: float) -> Array:
	var best := []
	var bd := 26.0
	var q := Vector2(x, z)
	for i in range(-1, 2):
		for j in range(-1, 2):
			for seg in _piste_grid.get(Vector2i(floori(x / 32.0) + i, floori(z / 32.0) + j), []):
				var d := Geometry2D.get_closest_point_to_segment(q, seg[0], seg[1]).distance_to(q)
				if d < bd: bd = d; best = seg
	return best

## hors-piste : l'itinéraire suivi, sinon le lieu déjà découvert le plus proche
func _where(p: Vector2) -> String:
	var bd := 45.0; var o := ""
	for s in _wild:
		if absf(s[0].x - p.x) > 80.0 or absf(s[0].y - p.y) > 80.0: continue
		var d := Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p)
		if d < bd: bd = d; o = "   ·   " + str(s[2])
	if o != "": return o
	bd = 650.0
	for l in monde.places:
		if l.k in ["trouvaille", "decor", "secret"] or not monde.found.has(l.n): continue
		var d := Vector2(l.x, l.z).distance_to(p)
		if d < bd: bd = d; o = "   ·   " + str(l.n)
	return o

func _update_hud(dt: float) -> void:
	var hide := menu.visible
	for c in [hud_badge, mini_map, hud_speed.get_parent().get_parent(), hud_msg]: c.visible = not hide
	hud_speed.text = str(roundi(skier.speed() * 3.6))
	hud_alt.text = "km/h   ·   %d m" % roundi(skier.pos.y)
	var ps := _piste_at(skier.pos.x, skier.pos.z)
	var sb: StyleBoxFlat = hud_badge.get_theme_stylebox("panel"); var tone: Color
	if ps.size() > 0 and str(ps[2]) != "":
		var dinfo: Array = DIFF.get(ps[3], ["", Color.GRAY])
		hud_piste.text = str(ps[2]); tone = dinfo[1]
	else:
		_area_t -= dt
		if _area_t <= 0.0: _area_t = 0.4; _area = _where(Vector2(skier.pos.x, skier.pos.z))
		hud_piste.text = ("Hors-piste" + _area) if skier.on_piste < 0.3 else "Liaison"
		tone = Color(0.78, 0.40, 0.05) if skier.on_piste < 0.3 else Color(0.25, 0.32, 0.42)
	if sb.bg_color != tone: sb.bg_color = tone
	var racing := slalom.state in ["run", "count"] and not hide
	hud_msg.modulate = Color(1.0, 0.36, 0.30) if racing and slalom.bad and slalom.split_t > 0.0 else Color.WHITE
	if slalom.state == "done":
		_slalom_t -= dt
		if _slalom_t <= 0.0: slalom.stop(); crowd.quiet = false; chrono.reset(); chrono.visible = true
	var c := chrono.shown
	if slalom.state == "done": c = _slalom_end
	elif racing: c = {"title": "Slalom  ·  Cachette", "time": slalom.total(), "k": float(slalom.next) / (slalom.gates.size() - 1), "diff": "intermediate", "hot": 0,
		"info": "Porte %d / %d" % [mini(slalom.next, slalom.gates.size() - 1), slalom.gates.size() - 1] + ("" if slalom.best.is_empty() else "   Record " + GameMenu.fmt(slalom.best.time))}
	hud_panel.visible = not c.is_empty() and not hide
	if hud_panel.visible:
		var tt: String = c.title if c.has("title") and str(c.title).begins_with("Slalom") else "Chrono  ·  " + str(c.title)
		if hud_title.text != tt: hud_title.text = tt; (hud_title.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = DIFF.get(c.diff, ["", Color.GRAY])[1]; _fit_panel()
		hud_time.visible = c.time >= 0.0; hud_bar.visible = c.k >= 0.0; hud_bar.value = maxf(0.0, c.k)
		if hud_time.visible: hud_time.text = GameMenu.fmt(c.time)
		if hud_info.text != c.info: hud_info.text = c.info; _fit_panel()
		hud_info.modulate = [Color(1.0, 0.45, 0.38), Color.WHITE, Color(0.55, 1.0, 0.62)][int(c.hot) + 1]
	if racing:
		if slalom.state == "count": hud_msg.text = str(ceili(slalom.count)) + "\n" + slalom.goals(); _msg_t = 0.05
		elif slalom.time < 0.8: hud_msg.text = "Partez !"; _msg_t = 0.05
		elif slalom.split_t > 0.0: hud_msg.text = slalom.split_msg; _msg_t = 0.05
	if _first_run and not menu.visible and not map_view.visible and slalom.state == "off": _first_run = false; _hint_t = 12.0      # première fois sur les skis, d'où qu'on parte
	_hint_t -= dt; hud.modulate.a = clampf(_hint_t, 0.0, 1.0); hud.visible = not hide and _hint_t > 0.0
	hud_fps.visible = bench.on or bool(menu.opts.fps)
	if hud_fps.visible: hud_fps.text = bench.label() if bench.on else "%d images/s" % Engine.get_frames_per_second()
	_find_t -= dt; hud_find.visible = _find_t > 0.0 and not hide and not map_view.visible; hud_find.modulate.a = clampf(_find_t * 2.5, 0.0, 1.0); hud_find.position.x = (hud_find.get_parent_control().size.x if hud_find.get_parent_control() != null else get_viewport().get_visible_rect().size.x) / 2.0 - hud_find.size.x / 2.0
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0: hud_msg.text = ""
	hud_msg.visible = hud_msg.text != "" and not hide
	if hud_msg.offset_left != 0.0 or hud_msg.offset_right != 0.0: hud_msg.offset_left = 0.0; hud_msg.offset_right = 0.0
	var at := Vector2(skier.pos.x, skier.pos.z)      # redessinée seulement quand elle a bougé d'un tiers de pixel ou tourné d'un degré
	if at.distance_squared_to(mini_map.center) > 0.5 or absf(angle_difference(skier.yaw, mini_map.player_yaw)) > 0.02:
		mini_map.center = at; mini_map.player = skier.pos; mini_map.player_yaw = skier.yaw; mini_map.queue_redraw()
	if map_view.visible:
		map_view.player = skier.pos; map_view.player_yaw = skier.yaw
