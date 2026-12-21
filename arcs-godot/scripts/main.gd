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
var hud: Label
var hud_speed: Label
var hud_piste: Label
var hud_msg: Label
var tracks: Tracks
var spray: GPUParticles3D
var map_view: MapView
var mini_map: MapView
var cam_zoom := 1.0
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
var spawn := Vector3.ZERO
var spawn_yaw := 0.0
const STEP := 1.0 / 120.0
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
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
var hud_fps: Label
var look_off := Vector2.ZERO        # regard libre (clic droit ou stick droit)
var rocks: Rocks
var args := {}
var frames := 0
const SUN_DIR := Vector3(-0.68, 0.47, 0.57)   # après-midi, soleil au sud-ouest, 28° au-dessus de l'horizon : les pistes sont au soleil

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	core = HeightField.new("res://data/core_low.f32", 2048, 2048.0)
	mid = HeightField.new("res://data/mid_low.f32", 1024, 8192.0)
	far = HeightField.new("res://data/far_low.f32", 2048, 40960.0)
	_environment()
	var tex := {
		"core_mask": load("res://data/core_mask.png"), "mid_forest": load("res://data/mid_forest.png"),
		"groom": _groom_texture(),
		"core_tint": _raw_texture("res://data/core_tint.png"), "mid_tint": _raw_texture("res://data/mid_tint.png"),
		"sun_dir": SUN_DIR,
	}
	terrain = Terrain.new(core, mid, far, tex)
	add_child(terrain)
	mask = Mask.new("res://data/core_mask.png")
	forest = Forest.new("res://data/trees.f32", core, mask)
	add_child(forest)
	skier = Skier.new(core, mask, forest)
	_nature()
	font = load("res://fonts/BarlowCondensed-SemiBold.ttf"); font_bold = load("res://fonts/BarlowCondensed-Bold.ttf")
	features = JSON.parse_string(FileAccess.get_file_as_string("res://data/features.json"))
	station = Station.new(features, core, mid, mask, font_bold)
	add_child(station); skier.station = station
	crowd = Crowd.new(features, core, mask, station); add_child(crowd)
	slalom = Slalom.new(features, core, station, font_bold); add_child(slalom)
	_find_spawn()
	skier.place(spawn.x, spawn.z, spawn_yaw)
	body = SkierBody.new()
	add_child(body)
	tracks = Tracks.new(SUN_DIR)
	add_child(tracks)
	spray = _make_spray()
	add_child(spray)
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
			slalom.finished.connect(func(r): print("SLALOM ", r))
		elif sim > 0.0: _build_route(String(args.get("route", "Belvédère,Cachette")).split(","))
		while tsim < sim:
			skier.step(STEP, _pilot()); slalom.step(STEP, skier)
			for ev in skier.events:
				if ev == "crash": crashes += 1; print("CHUTE t=%.1f %s" % [tsim, skier.crash_msg])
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
				_update_body(0.05)
				_update_snow_fx()
			if slalom.state == "done": break
			if _route.size() > 0 and _route_i >= _route.size() - 1 and _route[-1].distance_to(Vector2(skier.pos.x, skier.pos.z)) < 15.0: break
		if log: print("FIN t=%.1f s, alt %d, chutes %d, hors-piste %.1f s" % [tsim, roundi(skier.pos.y), crashes, off])
		crowd.update(0.0, skier.pos)
		for i in 60: crowd.update(0.05, skier.pos)
		if args.has("cammode"): cam_mode = int(args["cammode"])
		_update_body(1.0)
		_update_camera(1.0, true)
		if args.has("side"):
			# --side=angle,distance,hauteur visée : tourne autour du skieur (0 = de face, 90 = sa gauche)
			var o := String(args["side"]).split(",")
			var ang := skier.yaw + deg_to_rad(float(o[0]))
			var dist := float(o[1]) if o.size() > 1 else 3.7
			var ty := float(o[2]) if o.size() > 2 else 0.8
			camera.position = skier.pos + Vector3(sin(ang), 0, cos(ang)) * dist + Vector3(0, ty + dist * 0.08, 0)
			camera.position.y = maxf(camera.position.y, _ground(camera.position.x, camera.position.z) + 0.4)
			camera.look_at(skier.pos + Vector3(0, ty, 0))
			if args.has("turn"):       # pose de virage imposée
				skier.lean = float(args["turn"]); _update_body(1.0)
	station.update(0.0, camera.position)
	terrain.update(camera.position)
	if args.has("page"): menu.open(args["page"], {"time": 71.42, "medal": "ARGENT", "record": true, "old": 73.0, "best": 71.42, "missed": 0})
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
	var b := FileAccess.get_file_as_bytes("res://data/groom.f32")
	return ImageTexture.create_from_image(Image.create_from_data(1024, 1024, false, Image.FORMAT_RGF, b))

func _environment() -> void:
	# ciel d'altitude par beau temps froid : bleu profond au zénith, horizon pâle et laiteux
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.17, 0.43, 0.76)
	sky_mat.sky_horizon_color = Color(0.72, 0.85, 0.93)
	sky_mat.sky_curve = 0.15
	sky_mat.sky_energy_multiplier = 1.25
	sky_mat.ground_bottom_color = Color(0.36, 0.38, 0.42)
	sky_mat.ground_horizon_color = Color(0.66, 0.74, 0.84)
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.06
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.80
	env.tonemap_white = 6.0
	env.ambient_light_energy = 0.88
	env.ambient_light_sky_contribution = 0.75
	env.ambient_light_color = Color(0.62, 0.75, 1.0)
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
	env.fog_sun_scatter = 0.12
	env.fog_height = 1250.0
	env.fog_height_density = 0.0012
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
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN_DIR, Vector3.UP)

## sapins et rochers à facettes (models/nature.glb)
func _nature() -> void:
	var kit := {}
	var g: Node3D = load("res://models/nature.glb").instantiate()
	for mi in g.find_children("*", "MeshInstance3D", true, false): kit[String(mi.name)] = mi.mesh
	g.free()
	var tree_mat := ShaderMaterial.new(); tree_mat.shader = load("res://shaders/lowpoly.gdshader")
	var rock_mat := tree_mat.duplicate(); rock_mat.set_shader_parameter("snow_on_top", 1.0)
	forest.build(tree_mat, ["Sapin0", "Sapin1", "Sapin2", "Loin0", "Loin1", "Loin2", "Tres0", "Tres1", "Tres2"].map(func(n): return kit[n]))
	rocks = Rocks.new("res://data/rocks.f32", core, rock_mat, ["Roche0", "Roche1", "Roche2", "Roche3"].map(func(n): return kit[n]))
	add_child(rocks)
	skier.rocks = rocks

## trois niveaux : ce qui coûte cher (ombres, lissage, résolution) baisse, le décor reste le même
func _apply_options() -> void:
	var q := int(menu.opts.quality)
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q < 2 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.67, 0.85, 1.0][q]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096][q], true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [180.0, 350.0, 600.0][q]
	env.ssao_enabled = q > 0
	env.glow_enabled = q > 0
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(menu.opts.volume))))
	hud_fps.visible = bool(menu.opts.fps)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not menu.visible:
		look_off = (look_off - e.relative * 0.0035).clamp(Vector2(-2.6, -0.7), Vector2(2.6, 0.8))
	if e is InputEventMouseButton and e.pressed and not map_view.visible and not menu.visible:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: cam_zoom = clampf(cam_zoom / 1.1, 0.5, 2.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam_zoom = clampf(cam_zoom * 1.1, 0.5, 2.5)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if not args.has("cam"):
		if Input.is_action_just_pressed("quit") or (menu.visible and Input.is_action_just_pressed("ui_cancel")):
			if map_view.visible: _toggle_map(false)
			elif menu.page == "options": _menu("back")
			elif menu.page == "pause": _menu("resume")
			elif not menu.visible: _open_pause()
		if Input.is_action_just_pressed("map") and not menu.visible: _toggle_map(not map_view.visible)
		if Input.is_action_just_pressed("reset") and not menu.visible: _restart()
		if Input.is_action_just_pressed("camera") and not menu.visible: cam_mode = (cam_mode + 1) % 3; _message(["Caméra proche", "Caméra large", "Première personne"][cam_mode], 1.0)
		var frozen := menu.visible or map_view.visible
		var hold := frozen or slalom.state == "count"
		var inp := {
			"steer": _steer_axis(dt), "tuck": Input.get_action_strength("tuck"),
			"brake": Input.get_action_strength("brake"), "push": Input.get_action_strength("tuck"), "jump": Input.is_action_pressed("jump"),
		}
		if not args.has("shot") and not hold:
			acc += dt
			while acc >= STEP:
				skier.step(STEP, inp); slalom.step(STEP, skier); acc -= STEP
		if not frozen:
			slalom.frame(dt)
			if not args.has("shot"):
				crowd.update(dt, skier.pos)
				if skier.crash_t <= 0.0:
					var hit := crowd.bump(skier.pos, skier.vel)
					if hit > 4.0: skier._crash("Collision !")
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
				_message(skier.crash_msg + "   (R : recommencer)", 2.5); audio.play("crash", 0.9)
			if ev == "jump": audio.play("pole", 0.7, 0.7)
			if ev == "land": audio.play("land", clampf(skier.speed() / 15.0, 0.3, 1.0))
			if ev == "edgewarn": _message("Attention : les carres décrochent !", 1.0)
		skier.events.clear()
		if not args.has("side"):
			_update_body(dt)
			_update_camera(dt, false)
		_update_snow_fx()
		_update_hud(dt)
		if skier.plant < _plant_prev - 0.5: audio.play("pole", 0.5)
		_plant_prev = skier.plant
		audio.update(dt, skier.speed(), skier.carve, skier.skid, skier.on_piste, skier.grounded, skier.crash_t > 0.0, frozen)
	if not (menu.visible and menu.page != "home") and not map_view.visible: station.update(dt, camera.position)
	var fs := clampf((skier.speed() - 6.0) / 22.0, 0.0, 1.0)
	flakes.global_position = camera.position + skier.vel * 0.35
	flakes.amount_ratio = 0.15 + 0.85 * fs
	terrain.update(camera.position)
	frames += 1
	if args.has("profil"): _profile()
	if args.has("shot") and frames == int(args.get("frames", "8")):
		get_viewport().get_texture().get_image().save_png(args["shot"])
		print("capture : ", args["shot"])
		if args.has("stats"):
			print("STATS triangles %d, objets %d, image %.0f ms" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), 1000.0 / maxf(0.01, Engine.get_frames_per_second())])
		get_tree().quit()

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
		"jump": [KEY_SPACE], "reset": [KEY_R], "camera": [KEY_C], "quit": [KEY_ESCAPE], "map": [KEY_M], "mute": [KEY_N], "fullscreen": [KEY_F11]}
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
	for e in [["quit", JOY_BUTTON_START], ["camera", JOY_BUTTON_Y], ["reset", JOY_BUTTON_X], ["map", JOY_BUTTON_BACK], ["brake", JOY_BUTTON_B]]:
		var jb := InputEventJoypadButton.new(); jb.button_index = e[1]; InputMap.action_add_event(e[0], jb)

func _update_body(dt: float) -> void:
	var up := skier.normal if skier.grounded else Vector3.UP
	var fwd := Vector3(sin(skier.yaw), 0, cos(skier.yaw))
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var left := up.cross(fwd)
	var b := Basis(left, up, fwd)
	var p := skier.pos
	if skier.crash_t > 0.0:
		b = b * Basis.from_euler(skier.tumble); p.y += 0.3
	body.global_transform = Transform3D(b, p)
	var ct := 0.15 + skier.carve * 0.35 + maxf(0.0, -skier.compress) * 0.6 + maxf(0.0, skier.compress) * 0.5 + (0.0 if skier.grounded else 0.25)
	crouch += (ct - crouch) * minf(1.0, dt * 8.0)
	body.pose(crouch, -skier.lean, skier.tuck, skier.t, skier.push, skier.brake, skier.plant, skier.plant_side, 1.0 if skier.crash_t > 0.0 else 0.0)

func _update_camera(dt: float, snap: bool) -> void:
	var p := skier.pos
	var head := Vector3(sin(skier.yaw), 0, cos(skier.yaw))
	var sp := skier.speed()
	var want := head
	if sp > 2.5: want = Vector3(skier.vel.x, 0, skier.vel.z).normalized().lerp(head, 0.3).normalized()
	cam_dir = want if snap else cam_dir.lerp(want, minf(1.0, dt * 2.5)).normalized()
	cam_dir = cam_dir.normalized()
	var target: Vector3
	var look: Vector3
	body.set_first_person(cam_mode == 2 and skier.crash_t <= 0.0)
	camera.near = 0.04 if cam_mode == 2 else 0.3
	if cam_mode == 2:
		# aux yeux du skieur : suit la tête (flexion, inclinaison), vibre avec la vitesse
		var eye := body.eye_position()
		var shake := minf(1.0, sp / 25.0) * 0.012
		eye += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
		# regard le long de la pente, un peu vers le bas (spatules en bas de l'écran), roulis modéré dans les virages
		var bb := body.global_transform.basis
		var fwd := bb.z.normalized()
		var upv := bb.y.normalized()
		var tilt := bb.x * (-skier.lean * 0.3)
		cam_pos = eye
		camera.position = eye
		var gz := fwd.rotated(Vector3.UP, look_off.x)
		camera.look_at(eye + gz * 10.0 - upv * (2.9 - look_off.y * 9.0), (Vector3.UP * 0.6 + upv * 0.4 + tilt).normalized())
		camera.fov = lerpf(camera.fov, 86.0 + minf(8.0, sp * 0.25), 1.0 if snap else minf(1.0, dt * 2.0))
		return
	else:
		var dist := ((6.6 + sp * 0.06) if cam_mode == 0 else 16.0) * cam_zoom
		var height := (3.3 if cam_mode == 0 else 8.5) * cam_zoom
		var back := cam_dir.rotated(Vector3.UP, look_off.x)
		# un sapin derrière le skieur : la caméra se rapproche au lieu d'entrer dedans
		for q in [1.0, 0.72, 0.48, 0.3]:
			target = p - back * dist * q
			var tr := forest.nearest(target.x, target.z, 3.0)
			if tr.i < 0 or tr.d > 1.2 + forest.hs[tr.i] * 0.13: break
		target.y = maxf(p.y + height + look_off.y * -3.0, core.height(target.x, target.z) + 1.4)
		look = p + back * 5.0 + Vector3(0, 1.0 + look_off.y * 3.0, 0)
	var k := 1.0 if snap else minf(1.0, dt * (30.0 if cam_mode == 2 else 6.0))
	cam_pos = cam_pos.lerp(target, k)
	cam_pos.y = maxf(cam_pos.y, core.height(cam_pos.x, cam_pos.z) + 1.2)
	cam_look = look if snap else cam_look.lerp(look, minf(1.0, dt * 10.0))
	camera.position = cam_pos
	camera.look_at(cam_look)
	camera.fov = lerpf(camera.fov, (74.0 if cam_mode == 2 else 62.0) + minf(22.0, sp * 0.62), 1.0 if snap else minf(1.0, dt * 2.0))

# --------------------------------------------------------------- neige : traces et gerbes
func _make_spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 400
	p.lifetime = 0.9
	p.local_coords = false
	p.emitting = false
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.18
	m.direction = Vector3(0, 1, 0)
	m.spread = 55.0
	m.initial_velocity_min = 1.2
	m.initial_velocity_max = 3.8
	m.gravity = Vector3(0, -5.5, 0)
	m.damping_min = 1.5; m.damping_max = 3.0
	m.scale_min = 0.5; m.scale_max = 1.6
	var fade := Gradient.new(); fade.set_color(0, Color(1, 1, 1, 0.85)); fade.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new(); gt.gradient = fade
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new(); q.size = Vector2(0.14, 0.14)
	var sm := StandardMaterial3D.new()
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	sm.albedo_color = Color(0.95, 0.97, 1.0)
	var dot := GradientTexture2D.new(); dot.fill = GradientTexture2D.FILL_RADIAL; dot.fill_from = Vector2(0.5, 0.5); dot.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0)); dot.gradient = g
	sm.albedo_texture = dot
	q.material = sm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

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
		tracks.add(pts, side, (0.12 + skier.skid * 0.40 + absf(skier.lean) * 0.05) * (1.7 - skier.on_piste * 0.7), 1.0 - skier.on_piste * 0.15)
	else:
		tracks.reset()
	var inten := skier.skid * minf(1.0, sp / 5.0) + skier.carve * 0.35 + (1.0 - skier.on_piste) * minf(1.0, sp / 12.0) * 0.5
	if skier.crash_t > 0.0 and sp > 2.0: inten = 0.6
	spray.emitting = (on or skier.crash_t > 0.0) and inten > 0.04
	spray.amount_ratio = clampf(inten, 0.05, 1.0)
	spray.global_position = skier.pos + Vector3(0, 0.15, 0)
	var pm := spray.process_material as ParticleProcessMaterial
	var outward := skier.normal.cross(skier.vel).normalized() * (-1.0 if skier.lean > 0.0 else 1.0)
	var dir := (skier.vel * 0.15 + outward * 0.8 + Vector3(0, 1, 0)).normalized()
	pm.direction = dir

# --------------------------------------------------------------- interface
## fines paillettes de neige dans l'air : donnent la vitesse
func _make_flakes() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 420; p.lifetime = 1.6; p.local_coords = false; p.preprocess = 1.0
	p.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(16, 7, 16)
	m.gravity = Vector3(0.4, -0.5, 0.2); m.initial_velocity_max = 0.6; m.spread = 180.0; m.scale_min = 0.5; m.scale_max = 1.3
	var a := Gradient.new(); a.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0]); a.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new(); gt.gradient = a; m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new(); q.size = Vector2(0.028, 0.028)
	var sm := StandardMaterial3D.new(); sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.vertex_color_use_as_albedo = true; q.material = sm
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
	hud_msg = _label(46, Color.WHITE, font_bold); hud_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _place(hud_msg, Control.PRESET_CENTER_TOP, Vector2(0, 150))
	# slalom
	hud_time = _label(84, Color.WHITE, font_bold); hud_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _place(hud_time, Control.PRESET_TOP_RIGHT, Vector2(-40, 18))
	hud_info = _label(32, Color(1, 1, 1, 0.92)); hud_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _place(hud_info, Control.PRESET_TOP_RIGHT, Vector2(-40, 120))
	hud_fps = _label(26, Color(0.75, 1.0, 0.7)); _place(hud_fps, Control.PRESET_TOP_LEFT, Vector2(24, 16))
	# rappel des commandes, seulement au début
	hud = _label(28, Color(1, 1, 1, 0.95)); hud.text = "←→ tourner     ↑ schuss     ↓ freiner     Espace saut     C caméra     Échap menu"
	_place(hud, Control.PRESET_CENTER_BOTTOM, Vector2(0, -44))
	var maptex: Texture2D = load("res://data/map.png")
	mini_map = MapView.new(maptex, lifts, true)
	mini_map.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); mini_map.offset_left = 36; mini_map.offset_right = 276; mini_map.offset_top = -276; mini_map.offset_bottom = -36
	mini_map.mpp = 2.2
	ui.add_child(mini_map)
	map_view = MapView.new(maptex, lifts, false)
	map_view.font = font
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT); map_view.visible = false
	map_view.teleport.connect(_spawn_at_lift)
	map_view.closed.connect(func(): _toggle_map(false))
	ui.add_child(map_view)
	menu = GameMenu.new(font, font_bold); menu.action.connect(_menu); ui.add_child(menu)
	slalom.finished.connect(func(r):
		audio.play("land", 0.8); if not args.has("sim"): menu.open("result", r))
	flakes = _make_flakes(); add_child(flakes)
	_apply_options()

func _open_pause() -> void:
	menu.open("pause", {"slalom": slalom.state != "off"})

func _menu(id: String) -> void:
	match id:
		"resume": menu.close()
		"free": menu.close(); slalom.stop(); _restart()
		"slalom": menu.close(); _start_slalom()
		"restart": menu.close(); _restart()
		"map": menu.close(); _toggle_map(true)
		"options": menu.open("options")
		"back": menu.open(menu._from, {"slalom": slalom.state != "off", "best": slalom.best.get("time", 0.0)})
		"apply": _apply_options()
		"home": slalom.stop(); _restart(); menu.open("home", {"best": slalom.best.get("time", 0.0)})
		"quit": get_tree().quit()

func _start_slalom() -> void:
	slalom.begin(); _hint_t = 0.0
	skier.place(slalom.start_pos.x, slalom.start_pos.z, slalom.start_yaw)
	_snap_view(); tracks.reset(); _msg_t = 0.0; hud_msg.text = ""

## téléportation : corps et caméra replacés d'un coup
func _snap_view() -> void:
	_update_body(1.0)
	_update_camera(1.0, true)

var _steer := 0.0
var _hint_t := 14.0
## clavier : la direction monte en 0,25 s (carving au lieu d'un dérapage brutal) ; stick : direct
func _steer_axis(dt: float) -> float:
	var want := Input.get_axis("left", "right")
	var sens := float(menu.opts.sens)
	var rate := sens * (7.0 if want == 0.0 else (9.0 if _steer * want < 0.0 else 4.0))
	_steer = move_toward(_steer, want, rate * dt)
	return _steer

func _toggle_map(on: bool) -> void:
	map_view.visible = on
	if on:
		map_view.center = Vector2(skier.pos.x, skier.pos.z)
		map_view.mpp = 2.4
		map_view.player = skier.pos; map_view.player_yaw = skier.yaw
		map_view.queue_redraw()

func _message(t: String, dur: float) -> void:
	hud_msg.text = t
	_msg_t = dur

func _restart() -> void:
	if slalom.state != "off": _start_slalom(); return
	_hint_t = 14.0
	skier.place(spawn.x, spawn.z, spawn_yaw)
	_snap_view()
	tracks.reset()
	_message("Belvédère, puis Cachette… ou la Mont-Blanc", 4.0)

func _spawn_at_lift(i: int) -> void:
	var top: Vector2 = lifts[i].top
	var st := _start_near(top, str(lifts[i].name))
	skier.place(st[0].x, st[0].z, st[1])
	_snap_view()
	tracks.reset()
	_toggle_map(false); slalom.stop(); _hint_t = 6.0
	_message("Sommet : " + str(lifts[i].name), 2.0)

const DIFF := {"novice": ["verte", Color(0.13, 0.64, 0.29)], "easy": ["bleue", Color(0.12, 0.44, 0.88)], "intermediate": ["rouge", Color(0.85, 0.15, 0.17)],
	"advanced": ["noire", Color(0.1, 0.1, 0.1)], "expert": ["noire", Color(0.1, 0.1, 0.1)], "freeride": ["itinéraire", Color(0.94, 0.54, 0.11)]}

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

func _update_hud(dt: float) -> void:
	var hide := menu.visible and menu.page in ["home", "result"]
	for c in [hud_badge, mini_map, hud_speed.get_parent().get_parent(), hud_msg]: c.visible = not hide
	hud_speed.text = str(roundi(skier.speed() * 3.6))
	hud_alt.text = "km/h   ·   %d m" % roundi(skier.pos.y)
	var ps := _piste_at(skier.pos.x, skier.pos.z)
	var sb: StyleBoxFlat = hud_badge.get_theme_stylebox("panel")
	if ps.size() > 0 and str(ps[2]) != "":
		var dinfo: Array = DIFF.get(ps[3], ["", Color.GRAY])
		hud_piste.text = str(ps[2]); sb.bg_color = dinfo[1]
	else:
		hud_piste.text = "Hors-piste" if skier.on_piste < 0.3 else "Liaison"
		sb.bg_color = Color(0.78, 0.40, 0.05) if skier.on_piste < 0.3 else Color(0.25, 0.32, 0.42)
	var run := slalom.state in ["run", "count"] and not hide
	hud_time.visible = run; hud_info.visible = run
	if run:
		hud_time.text = GameMenu.fmt(slalom.total())
		hud_info.text = "Porte %d / %d" % [mini(slalom.next, slalom.gates.size() - 1), slalom.gates.size() - 1] + ("" if slalom.best.is_empty() else "\nRecord " + GameMenu.fmt(slalom.best.time))
		if slalom.state == "count": hud_msg.text = str(ceili(slalom.count)); _msg_t = 0.05
		elif slalom.time < 0.8: hud_msg.text = "Partez !"; _msg_t = 0.05
		elif slalom.split_t > 0.0: hud_msg.text = slalom.split_msg; _msg_t = 0.05
	_hint_t -= dt; hud.modulate.a = clampf(_hint_t, 0.0, 1.0); hud.visible = not hide and _hint_t > 0.0
	if hud_fps.visible: hud_fps.text = "%d images/s" % Engine.get_frames_per_second()
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0: hud_msg.text = ""
	mini_map.center = Vector2(skier.pos.x, skier.pos.z)
	mini_map.player = skier.pos; mini_map.player_yaw = skier.yaw
	mini_map.queue_redraw()
	if map_view.visible:
		map_view.player = skier.pos; map_view.player_yaw = skier.yaw
