## Le monde à explorer (data/monde.json, tools/place_monde.gd) : lieux à découvrir, étoiles à ramasser, animaux qui détalent, ballons, parapentes et aigles dans le ciel.
class_name Monde
extends Node3D

const SAVE := "user://monde.json"
const REACH := {"lieu": 45.0, "village": 120.0, "restaurant": 55.0, "sommet": 48.0, "col": 40.0, "trouvaille": 30.0, "secret": 26.0}
const FAR := {"Bouquetin": 420.0, "Chamois": 420.0, "Renard": 260.0, "Lievre": 200.0, "Cairn": 700.0, "Panneau": 420.0, "Feu": 520.0, "Ratelier": 300.0, "Panorama": 700.0, "Igloo": 1100.0, "Tipi": 1500.0, "Croix": 1600.0, "Dameuse": 1300.0}      # au-delà : 2400 m
const HARD := {"Horloge": [[0, 0, 1.8, 1.8, 12.0]], "Chapelle": [[0, -0.6, 2.1, 3.2, 5.0], [0, 3.0, 0.9, 0.9, 8.0]], "Refuge": [[0, 0, 3.2, 2.4, 4.4]], "Alpage": [[0, 0, 2.6, 2.1, 2.9]], "Igloo": [[0, 0, 1.6, 1.7, 1.5]], "Croix": [[0, 0, 0.3, 0.3, 4.4]], "Cairn": [[0, 0, 0.75, 0.7, 1.5]], "Panorama": [[0, 0, 0.7, 0.7, 1.05]], "ArcheGlace": [[-6.0, 0, 1.5, 1.3, 4.0], [6.0, 0, 1.5, 1.3, 4.0]], "ArcheRoche": [[-7.4, 0, 2.0, 1.8, 5.0], [7.4, 0, 2.0, 1.8, 5.0]],
	"Cristaux": [[0, 0, 1.7, 1.7, 3.0]], "Dameuse": [[0, 0.3, 1.9, 3.2, 2.9]], "VieuxPylone": [[0, 0, 0.9, 0.9, 8.0]], "Tipi": [[0, 0, 1.8, 1.8, 2.6]], "Yeti": [[0, 0, 1.4, 1.5, 3.4]], "Panneau": [[0, 0, 0.12, 0.12, 2.4]], "Feu": [[-1.9, 0, 0.22, 0.9, 0.5], [1.9, 0, 0.22, 0.9, 0.5]]}
const HIT := {"Horloge": "Horloge !", "Chapelle": "Chapelle !", "Refuge": "Refuge !", "Alpage": "Chalet !", "Igloo": "Igloo !", "ArcheGlace": "Glace !", "Cristaux": "Glace !", "ArcheRoche": "Rocher !", "Dameuse": "Dameuse !", "Tipi": "Tipi !", "Yeti": "Yéti !", "VieuxPylone": "Pylône !"}
const TINT := [Color(0.55, 0.05, 0.05), Color(0.03, 0.16, 0.36), Color(0.62, 0.30, 0.03), Color(0.04, 0.26, 0.17)]
const WEAR := [["Noir", 0], ["Rouge", 0], ["Nuit", 15], ["Sapin", 40], ["Citron", 80], ["Glacier", 130], ["Braise", 190], ["Or", 260]]      # tenues : nom, étoiles à ramasser
signal discovered(place: Dictionary, n: int, total: int)
signal star(n: int, total: int, row: int)
var hf: HeightField
var station: Station
var places: Array = []           # lieux et trouvailles nommés : {n, k, s, x, z}
var stars: Array = []            # [Vector3, secteur, clef]
var found := {}
var taken := {}
var save := true
var _grid := {}                  # case de 128 m -> lieux
var _sg := {}                    # case de 32 m -> indices d'étoiles
var _mm := {}                    # indice d'étoile -> [MultiMesh, rang]
var _beasts := {}                # case de 64 m -> animaux
var _run := []
var _sky := []                   # [nœud, centre, rayon, vitesse, phase, sorte]
var _t := 0.0
var _row := 0
var _row_t := 0.0
var _dirty := 0.0

func _init(h: HeightField, st: Station) -> void:
	hf = h; station = st
	var kit := {}; var g: Node3D = load("res://models/monde.glb").instantiate()
	for mi in g.find_children("*", "MeshInstance3D", true, false): kit[String(mi.name)] = mi.mesh
	g.free()
	kit["Ratelier"] = station.kit["Ratelier"]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monde.json")); var i := 0
	if FileAccess.file_exists(SAVE):
		var o = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if o is Dictionary: found = o.get("lieux", {}); taken = o.get("etoiles", {})
	for l in d.lieux:
		i += 1
		if l.k != "decor":
			places.append(l); var k := Vector2i(floori(l.x / 128.0), floori(l.z / 128.0))
			if not _grid.has(k): _grid[k] = []
			_grid[k].append(l)
		var sets := {}
		for q in l.m:
			if not sets.has(q[0]): sets[q[0]] = []
			sets[q[0]].append(q)
		for nm in sets: _put(nm, kit[nm], sets[nm], i)
		if l.m.size() > 0 and l.m[0][0] == "Panneau":
			var q: Array = l.m[0]; var f := Vector3(sin(q[3]), 0, cos(q[3])); var t := Label3D.new(); t.text = l.n; t.font = station.font; t.font_size = 64; t.pixel_size = minf(0.0052, 1.75 / maxf(1.0, station.font.get_string_size(l.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)); t.outline_size = 0; t.modulate = Color(0.93, 0.90, 0.82); t.double_sided = false; t.visibility_range_end = 90.0
			t.position = Vector3(q[1], hf.height(q[1], q[2]) + 1.92, q[2]) + f * 0.16; t.rotation.y = q[3]; add_child(t)
	_stars(kit["Etoile"], d.etoiles); _heaven(kit)

func _put(nm: String, mesh: Mesh, list: Array, seed_: int) -> void:
	var base := nm.get_slice("_", 0); var c := Vector3.ZERO; var ts := []
	for q in list:
		var y := hf.height(q[1], q[2]); var b := Basis(Vector3.UP, q[3]); var sc: float = q[4]
		if HARD.has(base) and base in ["Refuge", "Alpage", "Igloo", "Tipi", "Dameuse", "ArcheGlace", "ArcheRoche"]:      # posé sur le point le plus bas de son emprise : rien ne flotte
			for e in HARD[base]:
				for a in 8: var w := b * Vector3(e[0] + cos(a * PI / 4) * e[2], 0, e[1] + sin(a * PI / 4) * e[3]) * sc; y = minf(y, hf.height(q[1] + w.x, q[2] + w.z) + (1.1 if base.begins_with("Arche") else 0.55 if base == "Refuge" else 0.4))
		if base in ["Bouquetin", "Chamois", "Dameuse"]:      # l'animal se tient sur la pente
			var up := hf.normal(q[1], q[2], 1.5).lerp(Vector3.UP, 0.55 if base != "Dameuse" else 0.0).normalized(); var f := b.z; f = (f - up * f.dot(up)).normalized(); b = Basis(up.cross(f), up, f)
		ts.append(Transform3D(b.scaled_local(Vector3.ONE * sc), Vector3(q[1], y - 0.04, q[2]))); c += ts[-1].origin / list.size()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = list.size()
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = station.mat; mi.position = c; mi.visibility_range_end = FAR.get(base, 2400.0)
	for i in list.size():
		var t: Transform3D = ts[i]; mm.set_instance_transform(i, Transform3D(t.basis, t.origin - c)); mm.set_instance_custom_data(i, TINT[(seed_ + i) % 4])
		for e in HARD.get(base, []): station.solids.box(Transform3D(t.basis.orthonormalized(), t.origin), Vector2(e[0], e[1]) * list[i][4], Vector2(e[2], e[3]) * list[i][4], -0.6, e[4] * list[i][4], HIT.get(base, "Attention !"))
		if base in ["Bouquetin", "Chamois", "Renard", "Lievre"]:
			var k := Vector2i(floori(t.origin.x / 64.0), floori(t.origin.z / 64.0))
			if not _beasts.has(k): _beasts[k] = []
			_beasts[k].append({"mm": mm, "i": i, "c": c, "p": t.origin, "home": t, "s": list[i][4], "k": base, "t": 0.0, "yaw": 0.0})
	if base in ["Bouquetin", "Chamois", "Renard", "Lievre"]: mi.custom_aabb = AABB(Vector3(-90, -60, -90), Vector3(180, 120, 180))      # elles courent hors de leur boîte d'origine
	add_child(mi)

func _stars(mesh: Mesh, list: Array) -> void:
	var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/etoile.gdshader"); var cells := {}
	for e in list:
		var p := Vector3(e[0], e[1], e[2]); var i := stars.size(); stars.append([p, e[3], "%d,%d" % [roundi(p.x), roundi(p.z)]])
		var k := Vector2i(floori(p.x / 1024.0), floori(p.z / 1024.0)); if not cells.has(k): cells[k] = []
		cells[k].append(i); var g := Vector2i(floori(p.x / 32.0), floori(p.z / 32.0)); if not _sg.has(g): _sg[g] = []
		_sg[g].append(i)
	for k in cells:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = cells[k].size()
		for j in cells[k].size():
			var i: int = cells[k][j]; _mm[i] = [mm, j]; mm.set_instance_custom_data(j, Color(fmod(i * 0.381966, 1.0), 0, 0)); mm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ZERO) if taken.has(stars[i][2]) else Basis(), stars[i][0]))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)

## ballons à l'ancre, parapentes et aigles en rond : des repères qui bougent à l'horizon
func _heaven(kit: Dictionary) -> void:
	var i := 0; var air := station.mat.duplicate() as ShaderMaterial; air.set_shader_parameter("ciel", 1.0)
	for e in [["Montgolfiere", 1500, 4250, 150, 60, 0.02], ["Montgolfiere", 1500, -300, 170, 50, -0.02], ["Montgolfiere", 4600, 300, 170, 70, 0.015], ["Montgolfiere", -900, 3500, 160, 60, 0.02], ["Montgolfiere", 3000, 2900, 220, 50, -0.02],
		["Parapente", 1150, 3500, 130, 190, 0.05], ["Parapente", 100, 300, 120, 170, -0.055], ["Parapente", 2900, 2900, 160, 230, 0.045], ["Parapente", 4500, -200, 140, 200, -0.05], ["Parapente", -700, 4000, 120, 190, 0.05],
		["Aigle", 3760, 4300, 60, 70, 0.16], ["Aigle", 401, 4504, 50, 60, -0.17], ["Aigle", 3950, 3300, 55, 80, 0.15], ["Aigle", 1300, 1400, 60, 75, 0.16], ["Aigle", 3300, 1500, 50, 65, -0.16], ["Aigle", 5000, 4900, 70, 90, 0.14]]:
		i += 1; var n := MultiMeshInstance3D.new(); var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = kit[e[0]]; mm.instance_count = 1; var s: float = {"Montgolfiere": 1.35, "Parapente": 1.0, "Aigle": 1.5}[e[0]]
		mm.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * s), Vector3.ZERO)); mm.set_instance_custom_data(0, TINT[i % 4]); n.multimesh = mm; n.material_override = air; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.visibility_range_end = {"Montgolfiere": 5000.0, "Parapente": 2200.0, "Aigle": 700.0}[e[0]]; add_child(n)
		_sky.append([n, Vector3(e[1], hf.height(e[1], e[2]) + e[3], e[2]), float(e[4]), float(e[5]), i * 1.7, e[0]])
	_fly()

func _fly() -> void:
	for s in _sky:
		var a: float = s[4] + _t * s[3]; var w := signf(s[3]); var n: Node3D = s[0]
		if s[5] == "Montgolfiere": n.position = s[1] + Vector3(cos(a) * s[2], sin(_t * 0.11 + s[4]) * 9.0, sin(a) * s[2]); n.rotation.y = a; continue
		n.position = s[1] + Vector3(cos(a) * s[2], sin(a * 2.3) * 7.0, sin(a) * s[2]); n.basis = Basis(Vector3.UP, atan2(-sin(a) * w, cos(a) * w)) * Basis(Vector3.BACK, 0.30 * w)

func total_stars(sec := "") -> Vector2i:      # (ramassées, en tout)
	var o := Vector2i.ZERO
	for s in stars:
		if sec == "" or s[1] == sec: o += Vector2i(1 if taken.has(s[2]) else 0, 1)
	return o
func total_places(sec := "") -> Vector2i:
	var o := Vector2i.ZERO
	for l in places:
		if sec == "" or l.s == sec: o += Vector2i(1 if found.has(l.n) else 0, 1)
	return o

## le lieu ignoré le plus proche, à moins de r mètres
func next(p: Vector2, r := 900.0) -> Dictionary:
	var out := {}
	for l in places:
		var d := Vector2(l.x, l.z).distance_to(p)
		if d < r and not found.has(l.n): r = d; out = l
	return out

func step(dt: float, p: Vector3) -> void:
	_t += dt; _fly(); _row_t -= dt
	if _row_t <= 0.0: _row = 0
	var at := Vector2(p.x, p.z)
	for i in range(-1, 2):
		for j in range(-1, 2):
			for l in _grid.get(Vector2i(floori(p.x / 128.0) + i, floori(p.z / 128.0) + j), []):
				if found.has(l.n) or Vector2(l.x, l.z).distance_to(at) > float(REACH[l.k]): continue
				found[l.n] = true; _dirty = 1.5; var n := total_places(); discovered.emit(l, n.x, n.y)
			for s in _sg.get(Vector2i(floori(p.x / 32.0) + i, floori(p.z / 32.0) + j), []):
				var o: Vector3 = stars[s][0] - (p + Vector3(0, 0.9, 0))
				if taken.has(stars[s][2]) or Vector2(o.x, o.z).length() > 2.7 or absf(o.y) > 3.4: continue
				taken[stars[s][2]] = true; _dirty = 1.5; var m: Array = _mm[s]; m[0].set_instance_transform(m[1], Transform3D(Basis().scaled(Vector3.ZERO), stars[s][0]))
				_row += 1; _row_t = 12.0; var n := total_stars(); star.emit(n.x, n.y, _row)
			for b in _beasts.get(Vector2i(floori(p.x / 64.0) + i, floori(p.z / 64.0) + j), []):
				if b.t == 0.0 and (b.p as Vector3).distance_to(p) < 24.0: _flee(b, p)
	for b in _run.duplicate(): _hop(b, dt)
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0: flush()

## un animal dérangé file de côté, par bonds, puis s'arrête plus loin
func _flee(b: Dictionary, p: Vector3) -> void:
	var away := Vector2(b.p.x - p.x, b.p.z - p.z).normalized(); var best := -1e9; b.t = 0.001; _run.append(b)
	for k in 9:
		var d := away.rotated((k - 4) * 0.35); var q := Vector2(b.p.x, b.p.z) + d * 30.0; var s := d.dot(away) - absf(hf.height(q.x, q.y) - b.p.y) / 22.0 - (3.0 if not station.hit(q, 3.0).is_empty() else 0.0)
		if s > best: best = s; b.yaw = atan2(d.x, d.y)
func _hop(b: Dictionary, dt: float) -> void:
	b.t += dt; var big: bool = b.k in ["Bouquetin", "Chamois"]; var life := 5.0 if big else 4.0; var sp := (8.5 if big else 10.0) * clampf(b.t * 3.0, 0.0, 1.0) * clampf((life - b.t) * 1.2, 0.0, 1.0)
	b.p += Vector3(sin(b.yaw), 0, cos(b.yaw)) * sp * dt; b.p.y = hf.height(b.p.x, b.p.z); var ph: float = b.t * (9.0 if big else 13.0); var k := sp / 9.0
	var bs := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, -0.32 * cos(ph) * k); (b.mm as MultiMesh).set_instance_transform(b.i, Transform3D(bs.scaled_local(Vector3.ONE * float(b.s)), b.p + Vector3(0, absf(sin(ph * 0.5)) * (0.75 if big else 0.5) * k, 0) - b.c))
	if b.t > life: _run.erase(b); b.t = 0.0 if (b.p as Vector3).distance_to(b.home.origin) < 60.0 else -1.0

func flush() -> void:
	_dirty = 0.0
	if not save: return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"lieux": found, "etoiles": taken}))
func _exit_tree() -> void:
	if _dirty > 0.0: flush()
