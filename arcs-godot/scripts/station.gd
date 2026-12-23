## La station : remontées qui tournent, bâtiments (emprises OpenStreetMap), jalons, disques et flèches de pistes.
class_name Station
extends Node3D

const COLORS := {"novice": Color(0.02, 0.36, 0.10), "easy": Color(0.02, 0.17, 0.66), "intermediate": Color(0.66, 0.02, 0.03),
	"advanced": Color(0.02, 0.02, 0.025), "expert": Color(0.02, 0.02, 0.025), "freeride": Color(0.85, 0.3, 0.02)}
const SIX := ["Mont-Blanc", "Arpette", "Carreley", "Vagère", "Pré-Saint-Esprit"]
var hf: HeightField
var mid: HeightField
var mask: Mask
var kit := {}
var mat: ShaderMaterial
var font: Font
var lines: Array = []            # remontées : {path, cum, len, n, speed, mms, box}
var _polys := {}                 # case de 24 m -> emprises de bâtiments
var pylons := {}                 # case de 16 m -> [Vector2]
var gares: Array[Vector2] = []
var pads := {}                   # pylônes entourés d'un matelas
var props: Props
var solids: Solids
var labels: Array[Label3D] = []
var edges: Array = []            # points au bord des pistes (jeunes sapins)
var lift_near := 1e9             # distance de la caméra au pylône ou à la gare la plus proche (bruit de poulies)
var _t := 0.0
var _job := -1
var _far := []
var _job2 := -1
var _near_shapes := []

func _init(features: Dictionary, h: HeightField, md: HeightField, m: Mask, f: Font, so: Solids) -> void:
	solids = so; solids.station = self; props = Props.new(); props.station = self
	hf = h; mid = md; mask = m; font = f
	mat = ShaderMaterial.new(); mat.shader = load("res://shaders/objet.gdshader")
	var g: Node3D = load("res://models/station.glb").instantiate()
	for mi in g.find_children("*", "MeshInstance3D", true, false): kit[String(mi.name)] = mi.mesh
	g.free(); g = load("res://models/monde.glb").instantiate()
	for mi in g.find_children("GareTram", "MeshInstance3D", true, false): kit["GareTram"] = mi.mesh
	g.free()
	for l in features["lifts"]: _lift(l)
	_job2 = WorkerThreadPool.add_task(func(): _near_shapes = _shapes(features["buildings"], 512.0, true), true)      # pendant que les jalons se posent ; attendu par finish_near()
	_job = WorkerThreadPool.add_task(func(): _far = _shapes(features["farBuildings"], 2048.0, false), true)      # 0,6 s de calcul pur : sur un autre cœur, posé par finish()
	_marks(features["pistes"]); finish_near(); _life()

## lampadaires, râteliers, tables, bonshommes de neige et gens arrêtés (data/village.json, tools/make_village.py)
func _life() -> void:
	var v: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/village.json")); var i := 0
	for e in [["lampes", "Lampadaire", 700.0], ["rateliers", "Ratelier", 420.0], ["tables", "Table", 520.0], ["bonshommes", "Bonhomme", 300.0]]:
		var sets := {}
		for q in v[e[0]]:
			i += 1; var k := Vector2i(floori(q[0] / 256.0), floori(q[1] / 256.0))
			if not sets.has(k): sets[k] = []
			sets[k].append([Transform3D(Basis(Vector3.UP, q[2]), Vector3(q[0], _ground(q[0], q[1]) - 0.06, q[1])), [Color(0.50, 0.05, 0.05), Color(0.62, 0.32, 0.04), Color(0.04, 0.16, 0.36), Color(0.06, 0.28, 0.20)][i % 4]])
		for k in sets: _many(e[1], sets[k], e[2])
	for q in v["gens"]:
		i += 1; var mi := Crowd.figure(i, 12.0, 40.0, 380.0); var p := Vector3(q[0], _ground(q[0], q[1]) - 0.02, q[1]); var up := hf.normal(q[0], q[1], 1.5); var f := Vector3(sin(q[2]), 0, cos(q[2])); f = (f - up * f.dot(up)).normalized()
		mi.transform = Transform3D(Basis(up.cross(f), up, f).scaled_local(Vector3.ONE * (0.70 if i % 6 == 0 else 0.97)), p)
		add_child(mi); Crowd.bend(mi, [0.0, 0.12, -0.10][i % 3])
		solids.box(Transform3D(Basis(), p), Vector2.ZERO, Vector2(0.22, 0.22), -0.3, 1.7, "Pardon !")

func _ground(x: float, z: float) -> float:
	return hf.height(x, z) if hf.inside(x, z, 10.0) else mid.height(x, z)

## groupe d'exemplaires d'un même modèle ; items : [[Transform3D, Color], …]
func _many(name_: String, items: Array, far: float, parent: Node3D = self, shadow := true) -> MultiMeshInstance3D:
	var c := Vector3.ZERO
	for it in items: c += (it[0] as Transform3D).origin / items.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = kit[name_]; mm.instance_count = items.size()
	for i in items.size():
		var t: Transform3D = items[i][0]; t.origin -= c
		mm.set_instance_transform(i, t); mm.set_instance_custom_data(i, items[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm; mi.material_override = mat; mi.position = c; mi.visibility_range_end = far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	for i in items.size(): props.add(name_, mm, i, items[i][0], mi); _hard(name_, items[i][0], mi)
	return mi

func _text(t: String, pos: Vector3, yaw: float, px: float, far: float, col := Color(0.08, 0.09, 0.12)) -> void:
	var l := Label3D.new()
	l.text = t; l.font = font; l.font_size = 64; l.pixel_size = px; l.outline_size = 0
	l.modulate = col; l.position = pos; l.rotation.y = yaw; l.visibility_range_end = far
	l.shaded = false; l.double_sided = false
	add_child(l); labels.append(l)

## parties dures des grands objets (mesures : tools/make_station.py)
func _hard(nm: String, t: Transform3D, mi: Node3D) -> void:
	match nm:
		"Gare":
			for z in [3.5, -5.5]: solids.box(t, Vector2(0, z), Vector2(0.58, 0.68), -0.3, 4.2, "Gare !")
			solids.box(t, Vector2(0, -2.2), Vector2(1.27, 1.52), -0.3, 3.0, "Gare !")
			for x in [-7.0, 7.0]: solids.box(t, Vector2(x, 5.75), Vector2(0.06, 2.8), -0.3, 1.0, "Barrière !")
			solids.box(t, Vector2(-5.75, 5.6), Vector2(1.25, 0.08), -0.3, 1.15, "Portillon !", true)
		"GareTram": solids.box(t, Vector2(0, 1.5), Vector2(8.7, 8.0), -7.0, 13.0, "Gare !"); solids.box(t, Vector2(11.8, 6.5), Vector2(3.3, 1.2), 2.0, 3.4, "Passerelle !")
		"Cabane": solids.box(t, Vector2.ZERO, Vector2(1.55, 1.75), -0.5, 3.5, "Cabane !")
		"Depart", "Arrivee":
			var w := 3.6 if nm == "Depart" else 7.1
			for x in [-w, w]: solids.box(t, Vector2(x, 0), Vector2(0.45, 0.47), -0.3, 3.4, "Arche !", true, mi)
			solids.box(t, Vector2.ZERO, Vector2(w - 0.4, 0.47), 3.45, 4.35, "Arche !", true, mi)
		"Lampadaire": solids.box(t, Vector2.ZERO, Vector2(0.10, 0.10), -0.3, 3.9, "Lampadaire !")
		"Ratelier": solids.box(t, Vector2.ZERO, Vector2(1.5, 0.35), -0.3, 1.1, "Râtelier !")
		"Table": solids.box(t, Vector2.ZERO, Vector2(0.9, 0.85), -0.3, 0.8, "Table !")
		"Matelas": pads[Vector2(t.origin.x, t.origin.z)] = true

# ------------------------------------------------------------------ remontées
func _lift(l: Dictionary) -> void:
	var raw: Array = l["pts"]
	var pts: Array[Vector2] = []
	for q in raw:
		if hf.inside(q[0], q[1], 30.0): pts.append(Vector2(q[0], q[1]))
	if pts.size() < 2 or pts[0].distance_to(pts[-1]) < 60.0: return
	if _ground(pts[0].x, pts[0].y) > _ground(pts[-1].x, pts[-1].y): pts.reverse()
	var a := pts[0]
	var b := pts[-1]
	var type: String = l["type"]
	var drag := type in ["drag_lift", "t-bar", "platter"]
	var cabin := type in ["gondola", "cable_car"]
	var tram := type == "cable_car" and pts[0].distance_to(pts[-1]) > 500.0      # téléphérique : deux grandes bennes qui font la navette
	var gap := 1.1 if drag else (5.0 if tram else 2.9)
	var towers: Array[Vector2] = []
	for i in range(1, pts.size() - 1):
		if pts[i].distance_to(a) > 20.0 and pts[i].distance_to(b) > 20.0 and not _in_park(pts[i]): towers.append(pts[i])
	var knots: Array[Vector3] = [Vector3(a.x, _ground(a.x, a.y) + (3.6 if drag else 8.0 if tram else 5.0), a.y)]
	for q in towers: knots.append(Vector3(q.x, _ground(q.x, q.y) + (6.0 if drag else (18.0 if tram else (13.0 if cabin else 10.0))), q.y))
	knots.append(Vector3(b.x, _ground(b.x, b.y) + (3.6 if drag else 8.0 if tram else 5.0), b.y))
	# un siège descend à 2,9 m sous le câble (une perche à 2,5 m) : on rehausse ou on ajoute des pylônes jusqu'à ce que tout passe au-dessus de la neige
	var need := 3.6 if drag else ((8.6 if tram else 6.6) if cabin else 5.7)
	for pass_ in 40:
		var worst := 0.05; var wi := -1; var wp := Vector2.ZERO; var wu := 0.0
		for i in knots.size() - 1:
			var kd := knots[i + 1] - knots[i]; kd.y = 0; var L := kd.length(); kd /= maxf(L, 0.01)
			for s in range(1, ceili(L / 4.0)):
				var u := s * 4.0 / L; var c := knots[i].lerp(knots[i + 1], u); c.y -= 4.0 * u * (1.0 - u) * L * L * 0.00022
				var ends := minf(Vector2(c.x, c.z).distance_to(a), Vector2(c.x, c.z).distance_to(b)); var want := lerpf(minf(need, 3.3 if drag else 4.9), need, smoothstep(4.0, 24.0, ends))
				var g := maxf(_ground(c.x - kd.z * gap, c.z + kd.x * gap), _ground(c.x + kd.z * gap, c.z - kd.x * gap))
				if drag and _in_park(Vector2(c.x, c.z)): want = 5.6                       # le téléski passe au-dessus de l'entrée du snowpark
				if g + want - c.y > worst: worst = g + want - c.y; wi = i; wp = Vector2(c.x, c.z); wu = u
		if wi < 0: break
		var ni := wi if wu < 0.5 else wi + 1; var w := (1.0 - wu) if ni == wi else wu
		var tall := knots[ni].y - _ground(knots[ni].x, knots[ni].z)
		var bord := wp                                                          # jamais de pylône dans le parc : on le pose juste avant ou juste après
		if _in_park(wp):
			var along := Vector2(knots[wi + 1].x - knots[wi].x, knots[wi + 1].z - knots[wi].z).normalized() * (-1.0 if wu < 0.5 else 1.0)
			while _in_park(bord): bord += along * 2.0
			bord += along * 4.0
			if minf(bord.distance_to(Vector2(knots[wi].x, knots[wi].z)), bord.distance_to(Vector2(knots[wi + 1].x, knots[wi + 1].z))) < 12.0 and ni > 0 and ni < knots.size() - 1: knots[ni].y += worst / w + 0.05; continue
			wp = bord
		if ni > 0 and ni < knots.size() - 1 and tall + worst / w < (9.0 if drag else 17.0): knots[ni].y += worst / w + 0.05
		else: knots.insert(wi + 1, Vector3(wp.x, _ground(wp.x, wp.y) + need + 1.5, wp.y))
	var root := Node3D.new(); add_child(root)
	var futs := []; var heads := []; var pads := []
	var grey := Color(0.30, 0.33, 0.36)
	for i in range(1, knots.size() - 1):
		var k := knots[i]
		var d := (knots[i + 1] - knots[i - 1]); d.y = 0; d = d.normalized()
		var gy := _ground(k.x, k.z)
		futs.append([Transform3D(Basis().scaled(Vector3(1, k.y - gy + 1.0, 1)), Vector3(k.x, gy - 1.0, k.z)), grey])
		heads.append([Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), k + Vector3(0, 0.45, 0)), grey])
		var key := Vector2i(floori(k.x / 16.0), floori(k.z / 16.0))
		if not pylons.has(key): pylons[key] = []
		pylons[key].append(Vector2(k.x, k.z))
		if maxf(maxf(mask.piste(k.x - 4.0, k.z), mask.piste(k.x + 4.0, k.z)), maxf(mask.piste(k.x, k.z - 4.0), mask.piste(k.x, k.z + 4.0))) > 0.15: pads.append([Transform3D(Basis(), Vector3(k.x, gy, k.z)), Color(0.75, 0.05, 0.04)])
	if futs.size() > 0:
		_many("Fut", futs, 3000.0, root); _many("TetePerche" if drag else "Tete", heads, 2200.0, root)
	if pads.size() > 0: _many("Matelas", pads, 900.0, root)
	# boucle du câble : montée à droite, descente à gauche, flèche entre pylônes
	var up: Array[Vector3] = []
	var down: Array[Vector3] = []
	for i in knots.size() - 1:
		var p := knots[i]
		var q := knots[i + 1]
		var d := (q - p); d.y = 0; var L := d.length(); d = d / L
		var side := Vector3(-d.z, 0, d.x) * gap
		for s in 8:
			var u := s / 8.0
			var c := p.lerp(q, u) - Vector3(0, 4.0 * u * (1.0 - u) * L * L * 0.00022, 0)
			up.append(c + side); down.append(c - side)
	var ld := (knots[-1] - knots[-2]); ld.y = 0; ld = ld.normalized()
	up.append(knots[-1] + Vector3(-ld.z, 0, ld.x) * gap); down.append(knots[-1] - Vector3(-ld.z, 0, ld.x) * gap)
	var path := PackedVector3Array(up)
	down.reverse(); path.append_array(PackedVector3Array(down)); path.append(path[0])
	var cum := PackedFloat32Array(); cum.resize(path.size())
	for i in range(1, path.size()): cum[i] = cum[i - 1] + path[i].distance_to(path[i - 1])
	var rb := PackedVector3Array(); var rt := PackedVector3Array(); var ru := PackedVector2Array()      # ruban tourné vers l'œil, jamais plus fin qu'un pixel (shaders/cable.gdshader)
	for i in path.size():
		var tg := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized(); rb.append(path[i]); rb.append(path[i]); rt.append(tg); rt.append(tg); ru.append(Vector2(-1, 0)); ru.append(Vector2(1, 0))
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = rb; arr[Mesh.ARRAY_NORMAL] = rt; arr[Mesh.ARRAY_TEX_UV] = ru
	var cm := ArrayMesh.new(); cm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	var ci := MeshInstance3D.new(); ci.mesh = cm
	var cmat := ShaderMaterial.new(); cmat.shader = load("res://shaders/cable.gdshader")
	ci.material_override = cmat; ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ci.visibility_range_end = 1800.0; root.add_child(ci)
	# gares
	var tint := Color.from_hsv(fmod(absf(String(l["name"]).hash()) * 0.000137, 1.0) * 0.12 + 0.54, 0.55, 0.30)
	if not drag: gares.append(a); gares.append(b)
	for e in 2:
		var k := knots[0] if e == 0 else knots[-1]
		var o := knots[1] if e == 0 else knots[-2]
		var d := o - k; d.y = 0; d = d.normalized()
		var yaw := atan2(d.x, d.z)
		var gy := _ground(k.x, k.z)
		if drag:
			var sd := 4.0 if mask.piste(k.x + d.z * 4.0, k.z - d.x * 4.0) <= mask.piste(k.x - d.z * 4.0, k.z + d.x * 4.0) else -4.0      # du côté où l'on ne skie pas
			if mask.piste(k.x + d.z * sd, k.z - d.x * sd) < 0.6: _many("Cabane", [[Transform3D(Basis(Vector3.UP, yaw), Vector3(k.x, gy - 0.2, k.z) + Vector3(d.z, 0, -d.x) * sd), tint]], 1500.0, root)
		elif tram:
			_many("GareTram", [[Transform3D(Basis(Vector3.UP, yaw), Vector3(k.x, gy, k.z)), Color(0.45, 0.035, 0.03)]], 4000.0, root)
			_text(String(l["name"]).to_upper(), Vector3(k.x, gy + 1.9, k.z) + d * 9.88, yaw, 0.012, 350.0, Color(1, 1, 1))
		else:
			_many("Gare", [[Transform3D(Basis(Vector3.UP, yaw), Vector3(k.x, gy - 0.25, k.z)), tint]], 3000.0, root)
			_many("Cabane", [[Transform3D(Basis(Vector3.UP, yaw), Vector3(k.x, _ground(k.x + d.z * 8.5, k.z - d.x * 8.5) - 0.3, k.z) + Vector3(d.z, 0, -d.x) * 8.5), tint]], 1500.0, root)
			for f in [1.0, -1.0]:
				_text(String(l["name"]).to_upper(), Vector3(k.x, gy + 6.45, k.z) + d * (7.25 if f > 0 else -9.25), yaw + (0.0 if f > 0 else PI), 0.012, 350.0, Color(1, 1, 1))
	# véhicules
	# [au loin (simplifié, sans ombre) vide, au loin occupé, de près vide, de près occupé 1 et 2]
	var six: bool = l["name"] in SIX
	var names := ["Perche"] if drag else ([("Benne" if tram else "Cabine")] if cabin else (["Siege6_l0", "Siege6_l1", "Siege6_0", "Siege6_1", "Siege6_2"] if six else ["Siege4_l0", "Siege4_l1", "Siege4_0", "Siege4_1", "Siege4_2"]))
	var total := cum[-1]
	var n := 2 if tram else int(total / (12.0 if drag else (55.0 if cabin else 24.0)))
	var mms: Array[MultiMesh] = []
	var hue := fmod(absf(String(l["name"]).hash()) * 0.0000731, 1.0)
	for nm in names:
		var items := []
		for i in n: items.append([Transform3D(Basis(), path[0]), Color(0.62, 0.03, 0.03) if tram else Color.from_hsv(hue, 0.75, 0.38)])
		var mi := _many(nm, items, 900.0, root, not nm.contains("_l") and not drag)
		mi.position = Vector3.ZERO
		mms.append(mi.multimesh)
		var bb := AABB(path[0], Vector3.ZERO)
		for q in path: bb = bb.expand(q)
		mi.custom_aabb = bb.grow(5.0); mi.multimesh.custom_aabb = mi.custom_aabb
		mi.visibility_range_end = 0.0
	var box := AABB(path[0], Vector3.ZERO)
	for q in path: box = box.expand(q)
	var turn: Array[Basis] = []      # orientation des sièges sur chaque tronçon
	for i in path.size() - 1: var d := path[i + 1] - path[i]; turn.append(Basis(Vector3.UP, atan2(d.x, d.z)))
	lines.append({"path": path, "turn": turn, "cum": cum, "len": total, "n": n, "speed": 3.0 if drag else 5.0, "mms": mms, "knots": knots, "box": box, "far_box": box.grow(14.0), "half": cum[up.size() - 1], "t": -1.0, "tram": tram})

func _outside(b: AABB, planes: Array[Plane]) -> bool:
	for p in planes:
		if p.distance_to(b.get_support(-p.normal)) > 0.0: return true
	return false

func update(dt: float, cam: Vector3) -> void:
	_t += dt; var eye := get_viewport().get_camera_3d() if is_inside_tree() else null; var planes: Array[Plane] = eye.get_frustum() if eye != null else [] as Array[Plane]
	lift_near = 1e9
	for l in lines:
		var near: Vector3 = cam.clamp(l.box.position, l.box.end)
		var dc := near.distance_to(cam)
		var vis := dc < 1300.0
		if dc < 90.0:
			for q in l.knots: lift_near = minf(lift_near, cam.distance_to(q))
		if not vis:
			for m in l.mms:
				if m.visible_instance_count != 0: m.visible_instance_count = 0
			l.t = -1.0
		# câble entier hors champ, et assez loin pour que ses sièges ne projettent pas d'ombre : rien à déplacer (remis en place dès qu'il revient)
		if vis and dc > 165.0 and l.mms.size() > 1 and _outside(l.far_box, planes): l.t = -1.0; continue
		# au loin, on ne déplace les sièges que lorsqu'ils ont avancé de près d'un pixel
		if not vis or (dc > 260.0 and l.t >= 0.0 and _t - l.t < dc * 0.00013): continue
		l.t = _t
		var path: PackedVector3Array = l.path
		var cum: PackedFloat32Array = l.cum; var turn: Array[Basis] = l.turn
		var step: float = l.len / l.n
		if l.tram:                           # l'une monte pendant que l'autre descend, 12 s d'arrêt en gare
			var trip: float = l.half / 9.0; var q := fmod(_t + 30.0, 2.0 * (trip + 12.0)); var u := smoothstep(0.0, 1.0, clampf((q if q < trip + 12.0 else q - trip - 12.0) / trip, 0.0, 1.0))
			if q >= trip + 12.0: u = 1.0 - u
			for i in 2:
				var a: float = lerpf(6.0, l.half - 6.0, u) + (l.half if i == 1 else 0.0); var b := clampi(cum.bsearch(a) - 1, 0, turn.size() - 1)
				l.mms[0].set_instance_transform(i, Transform3D(turn[b], path[b].lerp(path[b + 1], (a - cum[b]) / maxf(0.001, cum[b + 1] - cum[b]))))
			l.mms[0].visible_instance_count = 2; continue
		var s := fmod(_t * l.speed, l.len)
		var k := cum.bsearch(s) - 1
		var multi: bool = l.mms.size() > 1
		var used := PackedInt32Array(); used.resize(l.mms.size())
		for i in l.n:
			while cum[k + 1] < s:
				k += 1
				if k >= cum.size() - 1: k = 0
			var p := path[k].lerp(path[k + 1], (s - cum[k]) / maxf(0.001, cum[k + 1] - cum[k]))
			var tr := Transform3D(turn[k], p)
			var v := 0
			if multi:
				# à la montée : sièges occupés ; à la descente : sièges vides
				var full: bool = s < l.half and i % 5 != 4
				if p.distance_squared_to(cam) < 160.0 * 160.0: v = (3 + i % 2) if full else 2
				else: v = 1 if full else 0
			l.mms[v].set_instance_transform(used[v], tr); used[v] += 1
			s += step
			if s >= l.len: s -= l.len; k = 0
		for q in used.size(): l.mms[q].visible_instance_count = used[q]

# ------------------------------------------------------------------ bâtiments
func finish_near() -> void: WorkerThreadPool.wait_for_task_completion(_job2); _place(_near_shapes, 512.0, true); _near_shapes = []

## attend les bâtiments lointains et les pose (à la fin du chargement)
func finish() -> void:
	if _job < 0: return
	WorkerThreadPool.wait_for_task_completion(_job); _job = -1; _place(_far, 2048.0, false); _far = []

## formes seulement (ni nœud ni carte graphique : peut tourner sur un autre cœur) : [case, façades, toits]
func _shapes(list: Array, chunk: float, solid: bool) -> Array:
	var walls := {}
	var roofs := {}
	var decks := {}
	var pal := [Color(0.27, 0.15, 0.085), Color(0.34, 0.20, 0.11), Color(0.62, 0.58, 0.52), Color(0.22, 0.13, 0.08), Color(0.50, 0.44, 0.38), Color(0.40, 0.25, 0.14)]
	var idx := 0
	for b in list:
		idx += 1
		var poly := PackedVector2Array()
		for q in b["pts"]: poly.append(Vector2(q[0], q[1]))
		if poly.size() > 1 and poly[0].distance_to(poly[-1]) < 0.05: poly.remove_at(poly.size() - 1)
		if poly.size() < 3: continue
		if _area(poly) < 0.0: poly.reverse()
		var area := _area(poly)
		var c := Vector2.ZERO
		var lo := INF; var hi := -INF
		for i in poly.size():
			var q := poly[i]
			c += q / poly.size()
			var gy := _ground(q.x, q.y); lo = minf(lo, gy); hi = maxf(hi, gy)
		if absf(area) < 14.0: continue
		if not solid and hf.inside(c.x, c.y, 0.0): continue
		var on_gare := false             # bâtiment relevé par OSM à l'emplacement d'une gare : la gare modélisée le remplace
		for q in gares:
			if q.distance_to(c) > 60.0: continue
			var dq := 0.0 if Geometry2D.is_point_in_polygon(q, poly) else INF
			for i in poly.size(): dq = minf(dq, Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()]).distance_to(q))
			if dq < (12.0 if absf(area) < 900.0 else 3.0): on_gare = true
		if on_gare: continue
		var h: float = clampf(float(b.get("h", 7.0)), 3.0, 45.0)
		var top := maxf(lo + h, hi + 2.4)
		var key := Vector2i(floori(c.x / chunk), floori(c.y / chunk))
		if not walls.has(key):
			walls[key] = SurfaceTool.new(); walls[key].begin(Mesh.PRIMITIVE_TRIANGLES)
			roofs[key] = SurfaceTool.new(); roofs[key].begin(Mesh.PRIMITIVE_TRIANGLES)
			decks[key] = SurfaceTool.new(); decks[key].begin(Mesh.PRIMITIVE_TRIANGLES)
		var o := Vector3((key.x + 0.5) * chunk, 0, (key.y + 0.5) * chunk)
		# toit à une pente, dans le sens de la montagne (comme les immeubles d'Arc 1600) ; petits chalets : deux pans
		var nrm := (hf if hf.inside(c.x, c.y, 10.0) else mid).normal(c.x, c.y, 12.0)
		var fall := Vector2(nrm.x, nrm.z).normalized() if Vector2(nrm.x, nrm.z).length() > 0.02 else Vector2(0, 1)
		var axis := fall
		var best := INF
		for i in poly.size():                       # aligné sur une façade
			var e := (poly[(i + 1) % poly.size()] - poly[i]).normalized()
			if poly[(i + 1) % poly.size()].distance_to(poly[i]) < 4.0: continue
			for w in [e, Vector2(-e.y, e.x), -e, Vector2(e.y, -e.x)]:
				if -w.dot(fall) < best: best = -w.dot(fall); axis = w
		var ext := 0.0
		for q in poly: ext = maxf(ext, absf((q - c).dot(axis)))
		var gable := absf(area) < 320.0
		var k := minf(0.42 if gable else 0.20, (4.0 if gable else 5.5) / maxf(ext, 1.0))
		var rz := func(q: Vector2) -> float:
			var u := (q - c).dot(axis)
			return top + (ext - absf(u)) * k if gable else top - u * k
		var col: Color = pal[idx % pal.size()]
		var seed := fmod(idx * 0.377, 1.0)
		var W: SurfaceTool = walls[key]
		# façades (coupées au faîte pour les pignons)
		var run := 0.0
		for i in poly.size():
			var q := poly[i]
			var r := poly[(i + 1) % poly.size()]
			var n2 := Vector2((r - q).y, -(r - q).x).normalized()
			var cuts := [q]
			var uq := (q - c).dot(axis); var ur := (r - c).dot(axis)
			if gable and uq * ur < 0.0: cuts.append(q.lerp(r, uq / (uq - ur)))
			cuts.append(r)
			for j in cuts.size() - 1:
				var A: Vector2 = cuts[j]; var B: Vector2 = cuts[j + 1]; var L := A.distance_to(B)
				var ya: float = rz.call(A); var yb: float = rz.call(B)
				var v := [Vector3(A.x, lo - 1.0, A.y) - o, Vector3(B.x, lo - 1.0, B.y) - o, Vector3(B.x, yb, B.y) - o, Vector3(A.x, ya, A.y) - o]
				var uv := [Vector2(run, -1.0), Vector2(run + L, -1.0), Vector2(run + L, yb - lo), Vector2(run, ya - lo)]
				_quad(W, v, Vector3(n2.x, 0, n2.y), uv, col, Vector2(seed, top - lo + 1.0))
				if solid and L > 5.0: _balconies(decks[key], A, B, n2, o, run, lo, minf(ya, yb), seed, col)
				run += L
		# toit : dalle de neige débordante
		var ov := Geometry2D.offset_polygon(poly, 0.9, Geometry2D.JOIN_MITER)
		var rp: PackedVector2Array = ov[0] if ov.size() > 0 else poly
		if _area(rp) < 0.0: rp.reverse()
		var R: SurfaceTool = roofs[key]
		var parts := [rp]
		for ci in clampi(int(absf(area) / 260.0), 1, 3):        # cheminées coiffées de neige
			var cp := c + Vector2(-axis.y, axis.x) * (ci - 0.5) * minf(9.0, ext * 0.5) + axis * minf(1.6, ext * 0.25)
			if not Geometry2D.is_point_in_polygon(cp, poly): continue
			var cy: float = rz.call(cp) + 0.4; var hw := 0.55
			var cc := [Vector2(-hw, -hw), Vector2(hw, -hw), Vector2(hw, hw), Vector2(-hw, hw)]
			for q4 in 4:
				var ca: Vector2 = cp + cc[q4]; var cb: Vector2 = cp + cc[(q4 + 1) % 4]; var nn: Vector2 = (cc[q4] + cc[(q4 + 1) % 4]).normalized()
				_quad(R, [Vector3(ca.x, cy, ca.y) - o, Vector3(cb.x, cy, cb.y) - o, Vector3(cb.x, cy + 1.7, cb.y) - o, Vector3(ca.x, cy + 1.7, ca.y) - o], Vector3(nn.x, 0, nn.y), [], Color(0.20, 0.15, 0.13))
			_quad(R, cc.map(func(q5): return Vector3(cp.x + q5.x * 1.25, cy + 1.95, cp.y + q5.y * 1.25) - o), Vector3.UP, [], Color(0.90, 0.93, 0.98))
		if gable:
			var far := 400.0; var t2 := Vector2(-axis.y, axis.x)
			var h1 := PackedVector2Array([c - t2 * far, c + t2 * far, c + t2 * far + axis * far, c - t2 * far + axis * far])
			var h2 := PackedVector2Array([c - t2 * far, c + t2 * far, c + t2 * far - axis * far, c - t2 * far - axis * far])
			parts = Geometry2D.intersect_polygons(rp, h1) + Geometry2D.intersect_polygons(rp, h2)
		var snow := Color(0.90, 0.93, 0.98)
		for part in parts:
			var tri := Geometry2D.triangulate_polygon(part)
			for i in range(0, tri.size(), 3):
				var tv := []; var bv := []
				for j in 3:
					var q: Vector2 = part[tri[i + j]]; var y: float = rz.call(q)
					tv.append(Vector3(q.x, y + 0.65, q.y) - o); bv.append(Vector3(q.x, y + 0.02, q.y) - o)
				_tri(R, tv, Vector3.UP, snow); _tri(R, bv, Vector3.DOWN, col * 0.55)
		for i in rp.size():
			var q := rp[i]
			var r := rp[(i + 1) % rp.size()]
			var n3 := Vector3((r - q).y, 0, -(r - q).x).normalized()
			var cuts := [q]
			var uq := (q - c).dot(axis); var ur := (r - c).dot(axis)
			if gable and uq * ur < 0.0: cuts.append(q.lerp(r, uq / (uq - ur)))
			cuts.append(r)
			for j in cuts.size() - 1:
				var A: Vector2 = cuts[j]; var B: Vector2 = cuts[j + 1]
				var ya: float = rz.call(A); var yb: float = rz.call(B)
				var lv := func(d0: float, d1: float) -> Array: return [Vector3(A.x, ya + d0, A.y) - o, Vector3(B.x, yb + d0, B.y) - o, Vector3(B.x, yb + d1, B.y) - o, Vector3(A.x, ya + d1, A.y) - o]
				_quad(R, lv.call(0.02, 0.2), n3, [], col * 0.55); _quad(R, lv.call(0.2, 0.65), n3, [], snow)
		if solid:
			var house := {"poly": poly, "rp": rp, "c": c, "axis": axis, "ext": ext, "k": k, "gable": gable, "top": top}
			var bb := Rect2(rp[0], Vector2.ZERO)
			for q in rp: bb = bb.expand(q)
			for i in range(floori(bb.position.x / 24.0), floori(bb.end.x / 24.0) + 1):
				for j in range(floori(bb.position.y / 24.0), floori(bb.end.y / 24.0) + 1):
					var ck := Vector2i(i, j)
					if not _polys.has(ck): _polys[ck] = []
					_polys[ck].append(house)
	return walls.keys().map(func(key): return [key, walls[key].commit_to_arrays(), roofs[key].commit_to_arrays(), decks[key].commit_to_arrays()])

static func _hash12(p: Vector2) -> float:
	var a := Vector3(p.x, p.y, p.x) * 0.1031; a = a - a.floor(); a += Vector3.ONE * a.dot(Vector3(a.y, a.z, a.x) + Vector3.ONE * 33.33); return fposmod((a.x + a.y) * a.z, 1.0)

## balcons de bois en relief, calés sur les travées et les étages dessinés par building.gdshader : dalle, garde-corps coiffé de neige, joues
func _balconies(D: SurfaceTool, A: Vector2, B: Vector2, n2: Vector2, o: Vector3, run: float, lo: float, roof_y: float, seed: float, col: Color) -> void:
	var style := _hash12(Vector2(seed * 37.0, 4.0)); var bay := lerpf(2.7, 4.4, style); var L := A.distance_to(B); var d := (B - A) / L; var n3 := Vector3(n2.x, 0, n2.y); var t3 := Vector3(d.x, 0, d.y)
	var b0 := ceili(run / bay + 0.05); var b1 := floori((run + L) / bay - 0.05); var long := 2 if style < 0.4 else (3 if style < 0.7 else 5); var share := lerpf(0.45, 0.8, fmod(style * 7.0, 1.0))
	var wood := Color(0.36, 0.20, 0.105).lerp(col, 0.10) * lerpf(0.95, 1.35, fmod(style * 13.0, 1.0)); var snow := Color(0.90, 0.93, 0.98); var dep := 1.05
	for fl in range(1, 16):
		var y := lo + fl * 2.9
		if y + 2.7 > roof_y: break
		var i := b0 - (fl % 2) * int(long / 2.0) * int(style < 0.55)
		while i < b1:
			var e := mini(i + long, b1); var s := maxi(i, b0); i += long
			if e - s < 1 or _hash12(Vector2(i * 3.7 + run, fl + seed * 91.0)) > share: continue
			var a := A + d * (s * bay - run + 0.10); var b := A + d * (e * bay - run - 0.10)
			if maxf(_ground(a.x, a.y), _ground(b.x, b.y)) > y - 1.6: continue
			var p := Vector3(a.x, y, a.y) - o; var q := Vector3(b.x, y, b.y) - o; var u := n3 * dep
			var up := func(k: float) -> Vector3: return Vector3(0, k, 0)
			_quad(D, [p + u + up.call(-0.10), q + u + up.call(-0.10), q + u + up.call(0.98), p + u + up.call(0.98)], n3, [], wood)      # garde-corps
			_quad(D, [p + u * 0.95 + up.call(0.1), q + u * 0.95 + up.call(0.1), q + u * 0.95 + up.call(0.98), p + u * 0.95 + up.call(0.98)], -n3, [], wood * 0.7)
			_quad(D, [p + up.call(-0.10), q + up.call(-0.10), q + u + up.call(-0.10), p + u + up.call(-0.10)], Vector3.DOWN, [], col * 0.45)
			_quad(D, [p + up.call(0.10), q + up.call(0.10), q + u + up.call(0.10), p + u + up.call(0.10)], Vector3.UP, [], snow * 0.9)
			_quad(D, [p + u * 0.86 + up.call(1.12), q + u * 0.86 + up.call(1.12), q + u * 1.06 + up.call(1.12), p + u * 1.06 + up.call(1.12)], Vector3.UP, [], snow)
			_quad(D, [p + u * 1.06 + up.call(0.96), q + u * 1.06 + up.call(0.96), q + u * 1.06 + up.call(1.12), p + u * 1.06 + up.call(1.12)], n3, [], snow)
			for z: Array in [[p, -t3], [q, t3]]:                  # joues : pleine hauteur un étage sur deux (façades d'Arc 1600)
				var h := 2.72 if style < 0.55 else 0.98; var c: Vector3 = z[0]
				for w: float in [1.0, -1.0]: _quad(D, [c + up.call(-0.10), c + u + up.call(-0.10), c + u + up.call(h), c + up.call(h)], (z[1] as Vector3) * w, [], wood * (0.92 if w > 0.0 else 0.7))

func _place(shapes: Array, chunk: float, solid: bool) -> void:
	var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/building.gdshader"); wm.set_shader_parameter("flat_deck", 0.0 if solid else 1.0)
	for s in shapes:
		var o := Vector3((s[0].x + 0.5) * chunk, 0, (s[0].y + 0.5) * chunk)
		for e in [[s[1], wm], [s[2], mat]]:
			var mi := MeshInstance3D.new(); mi.mesh = ArrayMesh.new(); mi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0]); mi.material_override = e[1]; mi.position = o
			mi.visibility_range_end = 4000.0 if solid else 0.0
			if not solid: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
		if s[3].is_empty() or s[3][Mesh.ARRAY_VERTEX] == null or s[3][Mesh.ARRAY_VERTEX].is_empty(): continue
		var bm := MeshInstance3D.new(); bm.mesh = ArrayMesh.new(); bm.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s[3]); bm.material_override = mat; bm.position = o; bm.visibility_range_end = 1500.0; add_child(bm)

static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size(): a += p[i].cross(p[(i + 1) % p.size()]) * 0.5
	return a

func _tri(st: SurfaceTool, v: Array, up: Vector3, col: Color, uv := [], uv2 := Vector2.ZERO) -> void:
	var cr: Vector3 = (v[1] - v[0]).cross(v[2] - v[0])
	var order := [0, 1, 2] if cr.dot(up) < 0.0 else [0, 2, 1]           # face avant de Godot : sens horaire
	var n := cr.normalized() * (1.0 if cr.dot(up) > 0.0 else -1.0)
	for i in order:
		st.set_color(col); st.set_normal(n); st.set_uv(uv[i] if uv.size() > 0 else Vector2.ZERO); st.set_uv2(uv2); st.add_vertex(v[i])

func _quad(st: SurfaceTool, v: Array, n: Vector3, uv: Array, col: Color, uv2 := Vector2.ZERO) -> void:
	_tri(st, [v[0], v[1], v[2]], n, col, [uv[0], uv[1], uv[2]] if uv.size() > 0 else [], uv2)
	_tri(st, [v[0], v[2], v[3]], n, col, [uv[0], uv[2], uv[3]] if uv.size() > 0 else [], uv2)

## collision : renvoie [point corrigé, normale sortante, message] ou []
func hit(p: Vector2, r: float, y := -INF) -> Array:
	var list: Array = _polys.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), [])
	for house in list:
		var poly: PackedVector2Array = house.poly
		if not Geometry2D.is_point_in_polygon(p, poly) or y > _roof(house, p) - 0.3: continue
		var best := []; var bd := INF; var any := []; var ad := INF
		for i in poly.size():
			var a := poly[i]; var b := poly[(i + 1) % poly.size()]; var q := Geometry2D.get_closest_point_to_segment(p, a, b); var d := q.distance_to(p)
			var n := Vector2((b - a).y, -(b - a).x).normalized()
			if d < ad: ad = d; any = [q + n * r, n, "Bâtiment !"]
			if d >= bd: continue
			var out := q + n * r                  # façade commune à deux immeubles : on ne sort pas par là
			if list.any(func(h2): return h2 != house and Geometry2D.is_point_in_polygon(out, h2.poly)): continue
			bd = d; best = [out, n, "Bâtiment !"]
		return best if not best.is_empty() else any
	return pylon(p, r)

func _in_park(q: Vector2) -> bool: return hf.parc != null and hf.parc.where(q).x > 0.0

func pylon(p: Vector2, r: float) -> Array:
	var c := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for q in pylons.get(c + Vector2i(i, j), []):
				var d: float = q.distance_to(p)
				var rad := 0.78 if pads.has(q) else 0.48
				if d < rad + r and d > 0.001: return [q + (p - q).normalized() * (rad + r), (p - q).normalized(), "Pylône !", pads.has(q)]
	return []

func _roof(h: Dictionary, p: Vector2) -> float:
	var u: float = (p - h.c).dot(h.axis)
	return 0.65 + (h.top + (h.ext - absf(u)) * h.k if h.gable else h.top - u * h.k)

## toit enneigé sous la hauteur y (-INF s'il n'y en a pas)
func roof(p: Vector2, y: float) -> float:
	var out := -INF
	for house in _polys.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), []):
		var h := _roof(house, p)
		if h < y and h > out and Geometry2D.is_point_in_polygon(p, house.rp): out = h
	return out

# ------------------------------------------------------------------ balisage
func _marks(pistes: Array) -> void:
	var used := {}
	var sets := {}
	var segs := {}                    # axes de toutes les pistes : aucun jalon au milieu d'un croisement
	for w in pistes.size():
		if pistes[w].get("area", false): continue
		var a: Array = pistes[w]["pts"]
		for i in a.size() - 1:
			var s0 := Vector2(a[i][0], a[i][1]); var s1 := Vector2(a[i + 1][0], a[i + 1][1])
			for u in ceili(s0.distance_to(s1) / 16.0) + 1:
				var c0 := s0.move_toward(s1, u * 16.0)
				var kk := Vector2i(floori(c0.x / 32.0), floori(c0.y / 32.0))
				if not segs.has(kk): segs[kk] = []
				segs[kk].append([s0, s1])
	var crossing := func(q: Vector2) -> bool:
		for i in range(-1, 2):
			for j in range(-1, 2):
				for e in segs.get(Vector2i(floori(q.x / 32.0) + i, floori(q.y / 32.0) + j), []):
					if Geometry2D.get_closest_point_to_segment(q, e[0], e[1]).distance_to(q) < 14.0: return true
		return false
	var put := func(nm: String, t: Transform3D, col: Color) -> void:
		var k := [nm, Vector2i(floori(t.origin.x / 384.0), floori(t.origin.z / 384.0))]
		if not sets.has(k): sets[k] = []
		sets[k].append([t, col])
	var signed := {}
	var col0 := Color(1.0, 0.42, 0.02)
	for p in pistes:
		if p.get("area", false) or p["diff"] == "park": continue
		var pts: Array[Vector2] = []
		for q in p["pts"]:
			if hf.inside(q[0], q[1], 60.0): pts.append(Vector2(q[0], q[1]))
		if pts.size() < 2: continue
		if _ground(pts[0].x, pts[0].y) < _ground(pts[-1].x, pts[-1].y): pts.reverse()
		var col: Color = COLORS.get(p["diff"], Color(0.02, 0.17, 0.66))
		var total := 0.0
		for i in pts.size() - 1: total += pts[i].distance_to(pts[i + 1])
		var s := 0.0
		var next := 12.0
		var count := 0
		for i in pts.size() - 1:
			var L := pts[i].distance_to(pts[i + 1])
			if L < 0.01: continue
			var d := (pts[i + 1] - pts[i]) / L
			while next < s + L:
				var c := pts[i] + d * (next - s)
				for side in [-1.0, 1.0]:
					var w: Vector2 = Vector2(-d.y, d.x) * side            # +1 : droite en descendant
					var e := 3.0
					while e < 42.0 and mask.piste(c.x + w.x * e, c.y + w.y * e) > 0.45: e += 1.0
					e = minf(e, 22.0)
					var q: Vector2 = c + w * (e + 0.6)
					edges.append([q, w])
					var g := Vector2i(floori(q.x / 11.0), floori(q.y / 11.0))
					if used.has(g) or mask.building(q.x, q.y) > 0.2 or crossing.call(q): continue
					used[g] = true
					var pos := Vector3(q.x, _ground(q.x, q.y), q.y)
					if side > 0.0 and count % 7 == 1 and String(p["name"]) != "":
						var yaw := atan2(-d.x, -d.y)                       # face au skieur qui descend
						put.call("Disque", Transform3D(Basis(Vector3.UP, yaw), pos), col)
						var f := Vector3(sin(yaw), 0, cos(yaw))
						_text(str(1 + int((total - next) / 175.0)), pos + Vector3(0, 2.2, 0) + f * 0.06, yaw, 0.0068, 110.0, Color.WHITE)
						_text(String(p["name"]), pos + Vector3(0, 1.93, 0) + f * 0.06, yaw, 0.0021, 45.0, Color.WHITE)
					else: put.call("JalonD" if side > 0.0 else "JalonG", Transform3D(Basis(Vector3.UP, randf() * TAU), pos), col)
				next += 24.0; count += 1
			s += L
		# flèche de direction au départ de chaque piste nommée
		if String(p["name"]) != "" and total > 120.0 and not signed.has(p["name"]):
			signed[p["name"]] = true
			var j := 1
			while j < pts.size() - 1 and pts[j].distance_to(pts[0]) < 14.0: j += 1
			var d := (pts[j] - pts[0]).normalized()
			var w := Vector2(-d.y, d.x)
			var q := pts[0] + d * 9.0 + w * 7.0
			var pos := Vector3(q.x, _ground(q.x, q.y), q.y)
			var face := atan2(-d.x, -d.y)
			put.call("Poteau", Transform3D(Basis(), pos), col)
			put.call("Fleche", Transform3D(Basis(Vector3.UP, face).scaled_local(Vector3(1.25, 1.35, 1)), pos + Vector3(0, 2.35, 0) + Vector3(sin(face), 0, cos(face)) * 0.11), col)
			_text(String(p["name"]), pos + Vector3(0, 2.35, 0) + Vector3(sin(face), 0, cos(face)) * 0.17, face, 0.0036, 130.0, Color.WHITE)
	# tremplins : deux fanions à la lèvre, deux au début de l'élan
	var jumps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json"))
	var built: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/kickers.json")) + jumps.filter(func(k): return k.lieu == "piste")
	for k in built:
		var f := Vector2(sin(k.yaw), cos(k.yaw)); var w := Vector2(-f.y, f.x)
		for e in [[-0.3, 1.0], [-0.3, -1.0], [-13.0, 1.0], [-13.0, -1.0]]:
			var q: Vector2 = Vector2(k.x, k.z) + f * e[0] + w * e[1] * (float(k.get("l", 4.2)) + 0.7)
			put.call("Fanion", Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.y) + (PI if e[1] < 0.0 else 0.0)).scaled(Vector3.ONE * 1.6), Vector3(q.x, _ground(q.x, q.y), q.y)), col0)
	# sauts naturels hors-piste (tools/make_jumps.py) : juste deux petits fanions orange à la lèvre, rien de peint
	for k in jumps:
		if k.lieu == "piste" or k.lieu == "vagues": continue
		var f := Vector2(sin(k.yaw), cos(k.yaw)); var w := Vector2(-f.y, f.x)
		for side in [-1.0, 1.0]:
			var q: Vector2 = Vector2(k.x, k.z) - f * 0.6 + w * side * (float(k.l) + 0.5)
			put.call("Fanion", Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.y) + (PI if side < 0.0 else 0.0)).scaled(Vector3.ONE * 1.25), Vector3(q.x, _ground(q.x, q.y), q.y)), Color(1.0, 0.42, 0.06))
	_paint(built)
	for k in sets: _many(k[0], sets[k], 850.0 if k[0] != "JalonG" and k[0] != "JalonD" else 650.0, self, false)

## peinture sur la neige : trois chevrons bleus sur l'élan des tremplins, bande orange sur la lèvre
func _paint(built: Array) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in built:
		var f := Vector2(sin(k.yaw), cos(k.yaw)); var w := Vector2(-f.y, f.x); var o := Vector2(k.x, k.z); var hw := float(k.get("l", 3.4)) + 0.4
		var strip := func(a: Vector2, b: Vector2, th: float, col: Color, rise := 0.0) -> void:       # bande de a à b (latéral, avance), épaisseur th le long de la piste
			for i in 14:
				var v := []
				for e in [[i, 0.0], [i + 1, 0.0], [i + 1, th], [i, th]]:
					var c: Vector2 = a.lerp(b, e[0] / 14.0); var q: Vector2 = o + w * c.x + f * (c.y + e[1])
					v.append(Vector3(q.x, _ground(q.x, q.y) + 0.09 + (rise if e[1] > 0.0 else 0.0), q.y))
				_quad(st, v, Vector3.UP, [], col)
		strip.call(Vector2(-hw, -1.3), Vector2(hw, -1.3), 0.95, Color(1.0, 0.30, 0.01), 0.14)      # inclinée vers l'arrivant : elle se voit de loin
		for s in [-3.4, -6.6, -9.8]:
			strip.call(Vector2(-1.7, s - 2.1), Vector2(0.0, s), 0.46, Color(0.16, 0.33, 0.66)); strip.call(Vector2(0.0, s), Vector2(1.7, s - 2.1), 0.46, Color(0.16, 0.33, 0.66))
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)

## jeunes sapins le long des pistes : le bord défile, on sent la vitesse (trop petits pour gêner, pas de collision)
var _young := []
func restyle(meshes: Array) -> void:
	for e in _young: e[0].mesh = meshes[e[1]]

func saplings(meshes: Array, m: Material) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	for i in 3: kit["Jeune%d" % i] = meshes[i]
	var sets := {}
	for e in edges:
		var n := rng.randi_range(0, 3)
		for j in n:
			var w: Vector2 = e[1]
			var q: Vector2 = e[0] + w * rng.randf_range(1.2, 6.0) + Vector2(-w.y, w.x) * rng.randf_range(-10.0, 10.0)
			if mask.piste(q.x, q.y) > 0.05 or mask.building(q.x, q.y) > 0.1: continue
			var y := _ground(q.x, q.y)
			if y > 2330.0 or rng.randf() < (y - 1950.0) / 480.0 or hf.normal(q.x, q.y).y < 0.8: continue
			var h := rng.randf_range(0.7, 2.3)
			var k := ["Jeune%d" % rng.randi_range(0, 2), Vector2i(floori(q.x / 256.0), floori(q.y / 256.0))]
			if not sets.has(k): sets[k] = []
			var v := rng.randf_range(0.9, 1.2)
			sets[k].append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h * 0.62, h, h * 0.62)), Vector3(q.x, y - 0.15, q.y)), Color(v, v, v)])
	for k in sets:
		var mi := _many(k[0], sets[k], 260.0, self, false); mi.material_override = m; _young.append([mi.multimesh, int(String(k[0]).right(1))])
