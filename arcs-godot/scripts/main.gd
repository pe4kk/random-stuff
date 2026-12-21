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
var pause_panel: PanelContainer
var paused := false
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
var style := 1                # 0 : réaliste, 1 : à facettes (touche V)
var _low_mat: ShaderMaterial
var _rock_mat: ShaderMaterial
var _nature := {}
var rocks: Rocks
var args := {}
var frames := 0
const SUN_DIR := Vector3(-0.68, 0.47, 0.57)   # après-midi, soleil au sud-ouest, 28° au-dessus de l'horizon : les pistes sont au soleil

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	core = HeightField.new("res://data/core_h.f32", 2048, 2048.0)
	mid = HeightField.new("res://data/mid_h.f32", 1024, 8192.0)
	far = HeightField.new("res://data/far_h.f32", 2048, 40960.0)
	_environment()
	var tex := {
		"core_mask": load("res://data/core_mask.png"), "mid_forest": load("res://data/mid_forest.png"),
		"groom": _groom_texture(),
		"snow_alb": load("res://textures/snow_02_diffuse.jpg"), "snow_nrm": load("res://textures/snow_02_nor_gl.jpg"),
		"snow_rgh": load("res://textures/snow_02_rough.jpg"),
		"rock_alb": load("res://textures/rock_face_diffuse.jpg"), "rock_nrm": load("res://textures/rock_face_nor_gl.jpg"),
		"arock_alb": load("res://textures/aerial_rocks_02_diffuse.jpg"), "arock_nrm": load("res://textures/aerial_rocks_02_nor_gl.jpg"),
		"sun_dir": SUN_DIR,
	}
	terrain = Terrain.new(core, mid, far, tex)
	add_child(terrain)
	mask = Mask.new("res://data/core_mask.png")
	forest = Forest.new("res://data/trees.f32", core, mask)
	add_child(forest)
	skier = Skier.new(core, mask, forest)
	_set_style(int(args.get("style", "1")))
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
		if sim > 0.0: _build_route(String(args.get("route", "Belvédère,Cachette")).split(","))
		while tsim < sim:
			skier.step(STEP, _pilot())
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
			if _route.size() > 0 and _route_i >= _route.size() - 1 and _route[-1].distance_to(Vector2(skier.pos.x, skier.pos.z)) < 15.0: break
		if log: print("FIN t=%.1f s, alt %d, chutes %d, hors-piste %.1f s" % [tsim, roundi(skier.pos.y), crashes, off])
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
	terrain.update(camera.position)

func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

func _ground(x: float, z: float) -> float:
	if core.inside(x, z, 10.0): return core.height(x, z)
	if mid.inside(x, z, 10.0): return mid.height(x, z)
	return far.height(x, z)

func _groom_texture() -> ImageTexture:
	var b := FileAccess.get_file_as_bytes("res://data/groom.f32")
	return ImageTexture.create_from_image(Image.create_from_data(1024, 1024, false, Image.FORMAT_RGF, b))

func _environment() -> void:
	# ciel d'altitude par beau temps froid : bleu profond au zénith, horizon pâle et laiteux
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.36, 0.72)
	sky_mat.sky_horizon_color = Color(0.66, 0.76, 0.88)
	sky_mat.sky_curve = 0.09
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
	env.tonemap_exposure = 1.1
	env.tonemap_white = 6.0
	env.ambient_light_energy = 1.05
	env.ambient_light_sky_contribution = 0.75
	env.ambient_light_color = Color(0.78, 0.83, 0.92)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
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
	env.fog_light_color = Color(0.7, 0.78, 0.9)
	env.fog_sun_scatter = 0.12
	env.fog_height = 1250.0
	env.fog_height_density = 0.0012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 3.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 600.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN_DIR, Vector3.UP)

## bascule entre le rendu réaliste et le style à facettes
func _set_style(st: int) -> void:
	style = st
	if _nature.is_empty():
		var g: Node3D = load("res://models/nature.glb").instantiate()
		for mi in g.find_children("*", "MeshInstance3D", true, false): _nature[String(mi.name)] = mi.mesh
		g.free()
		_low_mat = ShaderMaterial.new(); _low_mat.shader = load("res://shaders/lowpoly.gdshader")
		_rock_mat = _low_mat.duplicate(); _rock_mat.set_shader_parameter("snow_on_top", 1.0)
	forest.set_style(st, _low_mat, ["Sapin0", "Sapin1", "Sapin2", "Loin0", "Loin1", "Loin2"].map(func(n): return _nature[n]))
	if st == 1 and rocks == null:
		rocks = Rocks.new("res://data/rocks.f32", core, _rock_mat, ["Roche0", "Roche1", "Roche2", "Roche3"].map(func(n): return _nature[n]))
		add_child(rocks)
	if rocks != null: rocks.visible = st == 1
	skier.rocks = rocks if st == 1 else null
	terrain.material.set_shader_parameter("style", float(st))
	# ciel et lumière : aplat doux et ombres bleutées franches pour les facettes
	var low := st == 1
	sky_mat.sky_top_color = Color(0.20, 0.47, 0.78) if low else Color(0.16, 0.36, 0.72)
	sky_mat.sky_horizon_color = Color(0.74, 0.86, 0.93) if low else Color(0.66, 0.76, 0.88)
	sky_mat.sky_curve = 0.16 if low else 0.09
	env.tonemap_exposure = 0.84 if low else 0.86
	env.adjustment_saturation = 1.16 if low else 1.08
	env.ambient_light_color = Color(0.66, 0.78, 1.0) if low else Color(0.78, 0.83, 0.92)
	env.ambient_light_energy = 0.95 if low else 1.05
	env.fog_light_color = Color(0.72, 0.84, 0.95) if low else Color(0.7, 0.78, 0.9)
	sun.light_color = Color(1.0, 0.91, 0.78) if low else Color(1.0, 0.95, 0.88)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not map_view.visible:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: cam_zoom = clampf(cam_zoom / 1.1, 0.5, 2.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam_zoom = clampf(cam_zoom * 1.1, 0.5, 2.5)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if not args.has("cam"):
		if Input.is_action_just_pressed("quit"):
			if map_view.visible: _toggle_map(false)
			else: _toggle_pause(not paused)
		if Input.is_action_just_pressed("map"): _toggle_map(not map_view.visible)
		if Input.is_action_just_pressed("reset") and not paused: _restart()
		if Input.is_action_just_pressed("style") and not paused:
			_set_style(1 - style); _message("Style à facettes" if style == 1 else "Style réaliste", 1.5)
		if Input.is_action_just_pressed("camera"): cam_mode = (cam_mode + 1) % 3
		var frozen := paused or map_view.visible
		var inp := {
			"steer": _steer_axis(dt), "tuck": Input.get_action_strength("tuck"),
			"brake": Input.get_action_strength("brake"), "push": Input.get_action_strength("tuck"), "jump": Input.is_action_pressed("jump"),
		}
		if not args.has("shot") and not frozen:
			acc += dt
			while acc >= STEP:
				skier.step(STEP, inp); acc -= STEP
		if Input.is_action_just_pressed("fullscreen"):
			var w := get_window()
			w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN
		if Input.is_action_just_pressed("mute"):
			audio.toggle_mute(); _message("Son coupé" if audio.muted else "Son activé", 1.2)
		for ev in skier.events:
			if ev == "crash":
				_message(skier.crash_msg + "   (R : recommencer)", 2.5); audio.play("crash", 0.9)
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
	terrain.update(camera.position)
	frames += 1
	if args.has("shot") and frames == int(args.get("frames", "8")):
		get_viewport().get_texture().get_image().save_png(args["shot"])
		print("capture : ", args["shot"])
		if args.has("stats"):
			print("STATS triangles %d, objets %d, image %.0f ms" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), 1000.0 / maxf(0.01, Engine.get_frames_per_second())])
		get_tree().quit()

# --------------------------------------------------------------- jeu
func _find_spawn() -> void:
	features = JSON.parse_string(FileAccess.get_file_as_string("res://data/features.json"))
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
	while _route_i < _route.size() - 1 and _route[_route_i].distance_to(here) < 9.0 + sp * 0.7: _route_i += 1
	var to := _route[_route_i] - here
	var e := wrapf(atan2(to.x, to.y) - skier.yaw, -PI, PI)
	var vmax := float(args.get("vmax", "60")) / 3.6
	return {"steer": clampf(-e * 2.5, -1.0, 1.0), "tuck": 1.0 if absf(e) < 0.2 and sp < vmax * 0.8 else 0.0,
		"brake": 1.0 if sp > vmax or (absf(e) > 0.7 and sp > 8.0) else 0.0, "push": 1.0 if sp < 5.0 else 0.0, "jump": false}

func _inputs() -> void:
	var keys := {"left": [KEY_LEFT, KEY_A, KEY_Q], "right": [KEY_RIGHT, KEY_D], "tuck": [KEY_UP, KEY_W, KEY_Z], "brake": [KEY_DOWN, KEY_S],
		"jump": [KEY_SPACE], "reset": [KEY_R], "camera": [KEY_C], "style": [KEY_V], "quit": [KEY_ESCAPE], "map": [KEY_M], "mute": [KEY_N], "fullscreen": [KEY_F11]}
	for act in keys:
		if not InputMap.has_action(act): InputMap.add_action(act, 0.15)
		for k in keys[act]:
			var e := InputEventKey.new()
			# direction : position des touches ; lettres (M, N, R, C, V) : ce qui est écrit dessus, AZERTY compris
			if act in ["left", "right", "tuck", "brake"]: e.physical_keycode = k
			else: e.keycode = k
			InputMap.action_add_event(act, e)
	var pads := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "tuck": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for act in pads:
		var j := InputEventJoypadMotion.new(); j.axis = pads[act][0]; j.axis_value = pads[act][1]; InputMap.action_add_event(act, j)
	var b := InputEventJoypadButton.new(); b.button_index = JOY_BUTTON_A; InputMap.action_add_event("jump", b)

## skieur provisoire (remplacé à l'étape 2 par le personnage articulé)
func _placeholder_skier() -> Node3D:
	var root := Node3D.new()
	var suit := StandardMaterial3D.new(); suit.albedo_color = Color(0.75, 0.1, 0.12); suit.roughness = 0.6
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.08, 0.09, 0.12); dark.roughness = 0.7
	var ski_m := StandardMaterial3D.new(); ski_m.albedo_color = Color(0.1, 0.3, 0.9); ski_m.roughness = 0.3; ski_m.metallic = 0.2
	var helmet := StandardMaterial3D.new(); helmet.albedo_color = Color(0.92, 0.93, 0.95); helmet.roughness = 0.25
	for sx in [-0.12, 0.12]:
		var ski := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.09, 0.025, 1.7); ski.mesh = bm
		ski.material_override = ski_m; ski.position = Vector3(sx, 0.015, 0.05); root.add_child(ski)
		var leg := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.08; cm.height = 0.85; leg.mesh = cm
		leg.material_override = dark; leg.position = Vector3(sx * 0.9, 0.5, 0.05); leg.rotation.x = -0.35; root.add_child(leg)
	var torso := MeshInstance3D.new(); var tm := CapsuleMesh.new(); tm.radius = 0.19; tm.height = 0.75; torso.mesh = tm
	torso.material_override = suit; torso.position = Vector3(0, 1.15, 0.12); torso.rotation.x = 0.35; root.add_child(torso)
	var head := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.13; sm.height = 0.26; head.mesh = sm
	head.material_override = helmet; head.position = Vector3(0, 1.6, 0.3); root.add_child(head)
	return root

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
		camera.look_at(eye + fwd * 10.0 - upv * 4.6, (Vector3.UP * 0.6 + upv * 0.4 + tilt).normalized())
		camera.fov = lerpf(camera.fov, 86.0 + minf(8.0, sp * 0.25), 1.0 if snap else minf(1.0, dt * 2.0))
		return
	else:
		var dist := ((8.0 + sp * 0.08) if cam_mode == 0 else 18.0) * cam_zoom
		var height := (4.8 if cam_mode == 0 else 10.0) * cam_zoom
		target = p - cam_dir * dist
		target.y = maxf(p.y + height, core.height(target.x, target.z) + 1.5)
		look = p + cam_dir * 6.0 + Vector3(0, 0.9, 0)
	var k := 1.0 if snap else minf(1.0, dt * (30.0 if cam_mode == 2 else 6.0))
	cam_pos = cam_pos.lerp(target, k)
	cam_pos.y = maxf(cam_pos.y, core.height(cam_pos.x, cam_pos.z) + 1.2)
	cam_look = look if snap else cam_look.lerp(look, minf(1.0, dt * 10.0))
	camera.position = cam_pos
	camera.look_at(cam_look)
	camera.fov = lerpf(camera.fov, (74.0 if cam_mode == 2 else 62.0) + minf(16.0, sp * 0.45), 1.0 if snap else minf(1.0, dt * 2.0))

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
		tracks.add(pts, side, (0.26 + skier.skid * 0.35) * (1.5 - skier.on_piste * 0.5), 1.0 - skier.on_piste * 0.15)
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
func _label(size: int, col := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", 7)
	return l

func _build_ui() -> void:
	var cl := CanvasLayer.new(); add_child(cl)
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(root)
	hud = _label(15)       # rappel des commandes, en bas
	hud.text = "←→ tourner · ↑ schuss · ↓ freiner · Espace saut · R recommencer · C caméra · V style · molette zoom · M plan · N son · Échap menu"
	hud.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); hud.position = Vector2(-330, -30); root.add_child(hud)
	hud_piste = _label(24); hud_piste.set_anchors_preset(Control.PRESET_CENTER_TOP); hud_piste.position = Vector2(-120, 18); root.add_child(hud_piste)
	hud_speed = _label(40); hud_speed.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT); hud_speed.position = Vector2(-260, -150)
	hud_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hud_speed.size = Vector2(230, 90); root.add_child(hud_speed)
	hud_msg = _label(30); hud_msg.set_anchors_preset(Control.PRESET_CENTER_TOP); hud_msg.position = Vector2(-330, 120); root.add_child(hud_msg)
	var maptex: Texture2D = load("res://data/map.png")
	mini_map = MapView.new(maptex, lifts, true)
	mini_map.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); mini_map.position = Vector2(24, -244); mini_map.size = Vector2(220, 220)
	mini_map.mpp = 2.2
	root.add_child(mini_map)
	map_view = MapView.new(maptex, lifts, false)
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_view.visible = false
	map_view.teleport.connect(_spawn_at_lift)
	root.add_child(map_view)
	# menu pause
	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.position = Vector2(-180, -170); pause_panel.size = Vector2(360, 340)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12)
	pause_panel.add_child(vb)
	var title := _label(30); title.text = "Pause"; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(title)
	for item in [["Reprendre", func(): _toggle_pause(false)], ["Recommencer en haut du télésiège", func(): _toggle_pause(false); _restart()],
			["Plan des pistes (M)", func(): _toggle_pause(false); _toggle_map(true)], ["Caméra suivante (C)", func(): cam_mode = (cam_mode + 1) % 3],
			["Quitter le jeu", func(): get_tree().quit()]]:
		var bt := Button.new(); bt.text = item[0]; bt.add_theme_font_size_override("font_size", 20); bt.custom_minimum_size = Vector2(320, 46)
		bt.pressed.connect(item[1]); vb.add_child(bt)
	pause_panel.visible = false
	root.add_child(pause_panel)

## téléportation : corps et caméra replacés d'un coup
func _snap_view() -> void:
	_update_body(1.0)
	_update_camera(1.0, true)

var _steer := 0.0
## clavier : la direction monte en 0,25 s (carving au lieu d'un dérapage brutal) ; stick : direct
func _steer_axis(dt: float) -> float:
	var want := Input.get_axis("left", "right")
	var rate := 7.0 if want == 0.0 else (9.0 if _steer * want < 0.0 else 4.0)
	_steer = move_toward(_steer, want, rate * dt)
	return _steer

func _toggle_pause(on: bool) -> void:
	paused = on
	pause_panel.visible = on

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
	skier.place(spawn.x, spawn.z, spawn_yaw)
	_snap_view()
	tracks.reset()
	_message("Sommet du Mont-Blanc : suis Belvédère vers Cachette, ou plonge dans la Mont-Blanc", 5.0)

func _spawn_at_lift(i: int) -> void:
	var top: Vector2 = lifts[i].top
	var st := _start_near(top, str(lifts[i].name))
	skier.place(st[0].x, st[0].z, st[1])
	_snap_view()
	tracks.reset()
	_toggle_map(false)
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
	hud_speed.text = "%d km/h\n%d m" % [roundi(skier.speed() * 3.6), roundi(skier.pos.y)]
	var ps := _piste_at(skier.pos.x, skier.pos.z)
	if ps.size() > 0:
		var dinfo: Array = DIFF.get(ps[3], ["", Color.GRAY])
		hud_piste.text = "● " + str(ps[2]) + " · " + str(dinfo[0])
		hud_piste.add_theme_color_override("font_color", dinfo[1].lightened(0.35))
	else:
		hud_piste.text = "Hors-piste" if skier.on_piste < 0.3 else "Piste"
		hud_piste.add_theme_color_override("font_color", Color(1, 0.7, 0.35) if skier.on_piste < 0.3 else Color(1, 1, 1))
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0: hud_msg.text = ""
	mini_map.center = Vector2(skier.pos.x, skier.pos.z)
	mini_map.player = skier.pos; mini_map.player_yaw = skier.yaw
	mini_map.queue_redraw()
	if map_view.visible:
		map_view.player = skier.pos; map_view.player_yaw = skier.yaw
