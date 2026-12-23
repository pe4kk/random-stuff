## Autres skieurs : descendent les vraies pistes autour du joueur en enchaînant des virages.
class_name Crowd
extends Node3D

const COUNT := 24
# skieurs en même temps autour du joueur, au plus, par couleur de piste : du monde sur les vertes et bleues, peu sur les rouges, presque personne sur les noires
const MOST := {"novice": 24, "easy": 24, "intermediate": 8, "advanced": 2, "expert": 2, "freeride": 2}
var hf: HeightField
var paths: Array[Path] = []
var who: Array[One] = []
## une piste : axe, distances cumulées, et largeur libre tous les 4 m (INF : pas encore calculée)
class Path:
	var pts: PackedVector2Array
	var cum: PackedFloat32Array
	var len: float
	var box: Rect2
	var name: String
	var kind: String
	var lim: PackedVector2Array
	var narrow: PackedVector2Array
## un skieur
class One:
	var n: MeshInstance3D
	var size := 1.0
	var lean := 0.0
	var path := -1
	var fresh := false               # vient d'être placé : invisible tant que sa trace n'est pas prête
	var s := 0.0
	var v := 0.0
	var amp := 0.0
	var wl := 1.0
	var off := 0.0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var fall := 0.0
	var yaw := 0.0
	var ft := 0.0
	var fv := Vector3.ZERO
	var calm := 0.0
	var side := 1.0
	var spin := 0.0
	var lean0 := 0.0
	var cool := 0.0
	var wait := 0.0
	var slow := 1.0
	var sway := 0.0
	var shift := Vector2.ZERO
	var acc := 0.0
	var glide := Vector3.ZERO
var quiet := false              # pendant le slalom : personne sur Cachette
var _mine := []                 # [tronçon, distance] du joueur
var _mine_t := 0.0
var _me := Vector3.ZERO
var _turn := 0
var _shut := PackedByteArray()     # coupe en cours : places prises, tous les 50 cm de -12 à 12 m
var _budget := 0                   # coupes encore permises dans cette image
var station_: Station
var _rng := RandomNumberGenerator.new()

func _init(features: Dictionary, h: HeightField, mask: Mask, station: Station) -> void:
	hf = h; _rng.seed = 5; station_ = station
	for p in features["pistes"]:
		if p.get("area", false) or p["diff"] == "park": continue
		var pts := PackedVector2Array()
		for q in p["pts"]:
			if hf.inside(q[0], q[1], 80.0): pts.append(Vector2(q[0], q[1]))
		if pts.size() < 2: continue
		if hf.height(pts[0].x, pts[0].y) < hf.height(pts[-1].x, pts[-1].y): pts.reverse()
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()): cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		var box := Rect2(pts[0], Vector2.ZERO)
		for q in pts: box = box.expand(q)
		if cum[-1] > 200.0:
			var t := Path.new(); t.box = box.grow(36.0); t.pts = pts; t.cum = cum; t.len = cum[-1]; t.name = String(p["name"]); t.kind = _kind(p["diff"]); paths.append(t)
			t.lim.resize(int(t.len / 4.0) + 3); t.lim.fill(Vector2.INF); t.narrow = t.lim.duplicate()
	for i in COUNT:
		var w := One.new(); w.size = 0.70 if i % 8 == 4 else 0.94 + 0.03 * (i * 7 % 5); w.n = figure(i); add_child(w.n); who.append(w)

const NEAR := 16.0          # maillage fin, puis moyen, puis silhouette
const MID := 60.0
# tenues choisies pour aller ensemble (veste, pantalon, liseré, casque) ; le rouge vif est réservé au joueur
const DRESS := ["c4531a 23262d e9e4d8 e9e4d8", "1f4a86 c9a24b e8b63a 1b1d22", "e0a11f 2c3a52 24272e e9e4d8", "17786b 1d2026 e98a3a 17786b", "7a2f63 d9d4c8 e8a9c0 2a2230", "2d7ea3 262a33 f0ede4 e0a11f",
	"e6dfcd 3b5a45 c4531a 3b5a45", "49505a 14161a 7fd0c8 7fd0c8", "8fb23c 2b3138 1d2026 e9e4d8", "24304f 7d2e2a dfb34a dfb34a", "d8765a 4a4f5a f3e9da 24304f"]
static var _models: Array = []
## un skieur habillé : maillage fin de près, moyen, puis silhouette au loin (enfants du premier)
static func figure(i: int, near := NEAR, mid := MID, far := 900.0) -> MeshInstance3D:
	if _models.is_empty(): _models = load_models()
	var col := Array(String(DRESS[(i * 5 + i / 11) % DRESS.size()]).split(" ")).map(func(h): return Color(h)); col[0].a = 1.0 if i % 4 == 1 or i % 7 == 3 else 0.0; col[1].a = 1.0 if i % 5 == 2 or i % 3 == 1 else 0.0
	var out: MeshInstance3D = null
	for k in 3:
		var mi := MeshInstance3D.new(); mi.mesh = _models[k]
		for j in 4: mi.set_instance_shader_parameter(["jacket", "pants", "trim", "helmet"][j], col[j])
		mi.visibility_range_begin = [0.0, near, mid][k]; mi.visibility_range_end = [near, mid, far][k]
		if k == 0: out = mi
		else: out.add_child(mi)
	return out

## penche un skieur, à tous ses niveaux de détail : -1 à droite, 1 à gauche
static func bend(n: MeshInstance3D, k: float) -> void:
	n.set_instance_shader_parameter("lean", k)
	for c in n.get_children(): (c as MeshInstance3D).set_instance_shader_parameter("lean", k)

static func model() -> Mesh:
	if _models.is_empty(): _models = load_models()
	return _models[1]

static func load_models() -> Array:
	var f := FileAccess.open("res://data/foule.bin", FileAccess.READ); var out := []
	for q in f.get_32():
		var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/foule.gdshader"); sm.set_shader_parameter("tissu", q < 2)
		for nm in ["veste", "pantalon"]:
			for k in ["relief", "matiere"]: sm.set_shader_parameter(k + "_" + nm, load("res://models/tenue_%s_%s.png" % [nm, k]))
		var n := f.get_32(); var m := f.get_32(); var a := []; a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		for c in 3: a[[Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2][c]] = f.get_buffer(n * 8)
		a[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array(); a[Mesh.ARRAY_CUSTOM3] = f.get_buffer(n * 4); a[Mesh.ARRAY_INDEX] = f.get_buffer(m * 4).to_int32_array()
		var h := Mesh.ARRAY_CUSTOM_RGBA_HALF; var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (h << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (h << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (h << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT))
		am.surface_set_material(0, sm); am.custom_aabb = AABB(Vector3(-1.2, -0.4, -1.1), Vector3(2.4, 2.5, 2.4)); out.append(am)
	return out

## largeur libre à gauche et à droite de l'axe, tous les 4 m : les autres skieurs contournent sapins, rochers, murs et pylônes
var forest: Forest
var solids: Solids
func _free(path: Path, s: float) -> Vector2:
	var k := int(s / 4.0); var out := path.lim[k]
	if out.x != INF: return out
	var a := _at(path, k * 4.0); var c: Vector2 = a[0]; var f: Vector2 = a[1]; var side := Vector2(-f.y, f.x); out = Vector2.ZERO
	_shut.resize(49); _shut.fill(0)
	if forest != null:                         # chaque sapin et chaque pylône ferme d'un coup son morceau de la coupe
		for id in forest.around(c, 14.5): _close(Vector2(forest.xs[id] - c.x, forest.zs[id] - c.y), f, forest.rs[id] + 0.7)
		var g := Vector2i(floori(c.x / 16.0), floori(c.y / 16.0))
		for i in range(-2, 3):
			for j in range(-2, 3):
				for q: Vector2 in station_.pylons.get(g + Vector2i(i, j), []): _close(q - c, f, (0.78 if station_.pads.has(q) else 0.48) + 0.8)
	for sg in 2:
		var d := 0.0; var dir := -1.0 if sg == 0 else 1.0
		while d < 12.0 and _clear(c, side, dir * (d + 0.5)): d += 0.5
		out[sg] = maxf(0.0, d - 0.6) * dir
	if out == Vector2.ZERO:                    # l'axe lui-même est encombré : on passe du côté libre le plus proche
		for n in range(1, 24):
			var d := n * 0.5
			if _clear(c, side, d): out = Vector2(d + 0.4, d + 0.9); break
			if _clear(c, side, -d): out = Vector2(-d - 0.9, -d - 0.4); break
	path.lim[k] = out
	return out

## rond de rayon r posé en o (vu du milieu de la coupe) : les places qu'il couvre sont prises
func _close(o: Vector2, f: Vector2, r: float) -> void:
	var al := o.dot(f)
	if absf(al) >= r: return
	var la := f.cross(o); var hw := sqrt(r * r - al * al)
	for n in range(maxi(-24, floori((la - hw) * 2.0) + 1), mini(24, ceili((la + hw) * 2.0) - 1) + 1): _shut[n + 24] = 1

## passage commun aux points voisins
func _tight(p: Path, i: int) -> Vector2:
	var l := p.narrow[i]
	if l.x != INF: return l
	l = _free(p, clampf(i * 4.0, 0.0, p.len))
	for n in [-1, 1, 2]:
		var f := _free(p, clampf((i + n) * 4.0, 0.0, p.len))
		if f.x <= l.y and f.y >= l.x: l = Vector2(maxf(l.x, f.x), minf(l.y, f.y))
	p.narrow[i] = l
	return l

func _clear(c: Vector2, side: Vector2, d: float) -> bool:
	if forest == null: return true
	if _shut[roundi(d * 2.0) + 24] == 1: return false
	var q := c + side * d
	if not solids.near(q.x, q.y) and not solids.boxes.has(Solids._k(q.x, q.y)): return true      # ni roche, ni mur, ni cabane dans ce carré
	var y := hf.height(q.x, q.y)
	return solids.rocks.probe(Vector3(q.x, y + 0.7, q.y), 0.7) == Vector3.ZERO and solids.wall(q, 0.8, y + 0.2, y + 1.7).is_empty()

## les coupes dont un nouveau venu a besoin : quelques-unes par image, il apparaît quand elles sont là
func _prepared(w: One, all: bool) -> bool:
	var p := paths[w.path]; var k := int(w.s / 4.0)
	for j in range(maxi(0, k - 1), mini(int(p.len / 4.0), k + 4) + 1):
		if p.lim[j].x != INF: continue
		if _budget <= 0 and not all: return false
		_budget -= 1; _free(p, j * 4.0)
	return true

func _pt(path: Path, s: float) -> Vector2:
	var i := clampi(path.cum.bsearch(s) - 1, 0, path.pts.size() - 2)
	return path.pts[i].lerp(path.pts[i + 1], clampf((s - path.cum[i]) / maxf(0.01, path.cum[i + 1] - path.cum[i]), 0.0, 1.0))

func _at(path: Path, s: float) -> Array:
	var i := clampi(path.cum.bsearch(s) - 1, 0, path.pts.size() - 2)
	var a: Vector2 = path.pts[i]; var b: Vector2 = path.pts[i + 1]
	return [a.lerp(b, clampf((s - path.cum[i]) / maxf(0.01, path.cum[i + 1] - path.cum[i]), 0.0, 1.0)), (b - a).normalized()]

static func _kind(d: String) -> String: return {"novice": "easy", "expert": "advanced", "freeride": "advanced"}.get(d, d)

func _room(k: int) -> bool:
	var n := 0; var kind: String = paths[k].kind
	for w in who:
		if w.path >= 0 and paths[w.path].kind == kind: n += 1
	return n < int(MOST.get(kind, 2))

func _respawn(w: One, me: Vector3, first: bool) -> void:
	w.path = -1; w.fresh = false; w.wait = 1.0
	var idx := who.find(w)
	if idx % 3 != 0 and _rng.randf() < 0.8:      # petits groupes : deux amis suivent le premier
		var l := who[idx - idx % 3]
		if l.path >= 0 and _room(l.path):
			var gs: float = l.s + _rng.randf_range(5.0, 11.0) * (1.0 if idx % 3 == 1 else -1.0)
			if gs > 5.0 and gs < paths[l.path].len - 40.0 and _pt(paths[l.path], gs).distance_to(Vector2(me.x, me.z)) > (25.0 if first else 100.0):
				w.path = l.path; w.s = gs; w.v = l.v; w.amp = l.amp; w.wl = l.wl; w.off = l.off + _rng.randf_range(-3.0, 3.0); w.fall = 0.0; w.slow = 1.0; w.shift = Vector2.ZERO; _put(w); return
	var ahead := not _mine.is_empty() and _rng.randf() < 0.6
	for tries in 12:
		var k := _rng.randi() % paths.size()
		var s: float = _rng.randf() * (paths[k].len - 60.0)
		if ahead and tries < 6:                  # devant, sur la même piste : on les rattrape
			k = _mine[0]; s = _mine[1] + _rng.randf_range(28.0 if first else 105.0, 210.0)
			if s > paths[k].len - 40.0: continue
		if (quiet and paths[k].name == "Cachette") or not _room(k): continue
		var q := _pt(paths[k], s)
		var d := q.distance_to(Vector2(me.x, me.z))
		if d > (25.0 if first else 100.0) and d < 450.0:
			w.path = k; w.s = s; w.v = _rng.randf_range(6.5, 13.5); w.amp = _rng.randf_range(2.0, 6.0); w.wl = _rng.randf_range(26.0, 46.0); w.off = _rng.randf_range(-4.0, 4.0); w.fall = 0.0; w.slow = 1.0; w.shift = Vector2.ZERO
			_put(w); return
	w.path = -1; w.n.visible = false

func _put(w: One) -> void:
	var q := _pt(paths[w.path], w.s); w.pos = Vector3(q.x, hf.height(q.x, q.y), q.y); w.fresh = true; w.n.visible = false

## tronçon de piste où se trouve le joueur (recalculé deux fois par seconde)
func _locate(me: Vector3) -> void:
	_mine = []; var bd := 35.0; var q := Vector2(me.x, me.z)
	for k in paths.size():
		if not paths[k].box.has_point(q): continue
		var pts: PackedVector2Array = paths[k].pts
		for i in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])
			var d := c.distance_to(q)
			if d < bd: bd = d; _mine = [k, paths[k].cum[i] + c.distance_to(pts[i])]

func update(dt: float, me: Vector3) -> void:
	_me = me
	_mine_t -= dt
	if _mine_t <= 0.0: _mine_t = 0.5; _locate(me)
	# à plus de 45 m : calcul complet 30 fois par seconde (chacun son tour), glissade entre deux ; l'écart est rattrapé en glissant, jamais d'un coup
	_turn += 1; _budget = 5; var every := clampi(int(0.0334 / dt + 0.1), 1, 16) if dt > 0.0 else 1
	for i in who.size():
		var w := who[i]; w.wait -= dt; w.acc += dt
		var off := w.path >= 0 and w.fall <= 0.0 and not w.fresh and every > 1 and w.pos.distance_squared_to(me) > 2025.0
		if off and (_turn + i) % every != 0: w.n.position += w.glide * dt; continue
		var full := w.acc; var was := w.pos; var at := w.n.position + w.glide * dt; w.acc = 0.0
		_one(w, full, me)
		if off and full > 0.0 and w.path >= 0 and not w.fresh and w.pos.distance_squared_to(was) < 4.0 and w.n.position.distance_squared_to(at) < 1.0:
			w.glide = (w.n.position + w.pos - was - at) / full; w.n.position = at
		else: w.glide = Vector3.ZERO

func _one(w: One, dt: float, me: Vector3) -> void:
	if (w.path < 0 and w.wait <= 0.0) or w.path >= 0 and (w.pos.distance_to(me) > 480.0 or (quiet and paths[w.path].name == "Cachette")): _respawn(w, me, w.pos == Vector3.ZERO)
	if w.path < 0: return
	var new := w.fresh
	if new:
		if not _prepared(w, dt == 0.0): return
		w.fresh = false; w.n.visible = true
	w.cool = maxf(0.0, w.cool - dt)
	if w.fall > 0.0: _tumble(w, dt); return
	var p := paths[w.path]
	w.slow = minf(1.0, w.slow + dt / 2.5); w.sway = maxf(0.0, w.sway - dt); w.shift *= exp(-dt * 0.8)
	w.s += w.v * dt * maxf(0.12, w.slow)
	if w.s > p.len - 5.0: w.path = -1; return
	var a := _line(p, w); var q: Vector2 = a[0] + w.shift; var fwd: Vector2 = a[1]; var ph: float = a[2]
	var mv: Vector2 = q - Vector2(w.pos.x, w.pos.z); var most: float = 1.8 * w.v * dt + 0.01      # il s'écarte d'un obstacle en glissant, sans à-coup
	if dt > 0.0 and not new and mv.length() > most and mv.length() < 4.0: var cut := mv * (1.0 - most / mv.length()); q -= cut; w.shift -= cut
	w.vel = Vector3(fwd.x, 0, fwd.y) * w.v * w.slow; w.pos = Vector3(q.x, hf.height(q.x, q.y), q.y)
	var up := hf.normal(q.x, q.y, 1.5)
	var f := Vector3(fwd.x, 0, fwd.y); f = (f - up * f.dot(up)).normalized()
	var want := atan2(f.x, f.z)
	w.yaw = lerp_angle(w.yaw, want, minf(1.0, dt * 5.0)) if dt > 0.0 else want
	w.lean0 = sin(ph) * 0.32 * clampf(w.v / 10.0, 0.4, 1.0) * w.slow + sin(w.sway * 11.0) * 0.4 * w.sway
	_stand(w, up, w.lean0, 0.02)

## chute sur le côté : il bascule autour de ses skis, glisse, s'arrête, puis se relève et rejoint sa trace
func _tumble(w: One, dt: float) -> void:
	w.ft += dt
	var v: Vector3 = w.fv; var sp := v.length()
	var up := hf.normal(w.pos.x, w.pos.z, 1.5)
	v += (Vector3(0, -9.81, 0) + up * (9.81 * up.y)) * dt; v -= up * v.dot(up)
	v *= maxf(0.0, 1.0 - (7.6 + 0.35 * sp) * dt / maxf(sp, 0.05))
	var o := Vector3(w.pos.x - _me.x, 0, w.pos.z - _me.z); var l := o.length()      # au sol aussi, deux corps ne se traversent pas
	if l < 1.0 and l > 0.01: v += o * (minf(6.0, (1.0 - l) * 14.0) * dt * 6.0 / l)
	w.fv = v; w.pos += v * dt; w.pos.y = hf.height(w.pos.x, w.pos.z); w.vel = v
	w.spin *= exp(-dt * 1.8); w.yaw += w.spin * dt
	if v.length() < 0.6 or w.ft > 6.0: w.calm += dt
	var k := minf(1.0, w.ft / 0.38); k = k * k * (1.0 + 0.12 * sin(k * PI))          # il part doucement et tape la neige
	var out := smoothstep(0.7, 1.7, w.calm); k *= 1.0 - out
	_stand(w, up, w.lean0 * (1.0 - k) + w.side * 1.38 * k, 0.02 + 0.17 * k)
	if out >= 1.0:
		w.fall = 0.0; var p := paths[w.path]; w.s = clampf(w.s + _along(p, w), 0.0, p.len)
		w.shift = Vector2(w.pos.x, w.pos.z) - _line(p, w)[0]; w.slow = 0.0

func _along(p: Path, w: One) -> float:
	var a := _at(p, w.s); return (Vector2(w.pos.x, w.pos.z) - (a[0] as Vector2)).dot(a[1])

## trace en virages : [point, direction, phase]
func _line(p: Path, w: One) -> Array:
	# direction prise sur 16 m : elle tourne sans à-coup aux angles du tracé
	var dir := (_pt(p, minf(w.s + 8.0, p.len)) - _pt(p, maxf(w.s - 8.0, 0.0))).normalized(); var side := Vector2(-dir.y, dir.x); var ph := w.s / w.wl * TAU
	var fade := clampf(minf(w.s, p.len - w.s) / 25.0, 0.0, 1.0)
	var u := (sin(ph) * w.amp + w.off) * fade; var k := w.s / 4.0; var i := int(k)
	var l := _tight(p, i).lerp(_tight(p, i + 1.0), k - i)          # interpolé : la trace s'écarte en douceur
	return [_pt(p, w.s) + side * clampf(u, l.x, l.y), (dir + side * (cos(ph) * w.amp * TAU / w.wl)).normalized(), ph]

func _stand(w: One, up: Vector3, lean: float, lift: float) -> void:
	var f := Vector3(sin(w.yaw), 0, cos(w.yaw)); f = (f - up * f.dot(up)).normalized()
	# le virage est une vraie pose (genoux, buste, bras) ; ce qui dépasse, dans une chute, fait basculer tout le corps
	var k := clampf(-lean * 1.35 / 0.55, -1.0, 1.0); var rest := -lean - k * 0.55 if absf(lean) > 0.42 else 0.0
	if w.fall > 0.0: k = clampf(-w.lean0 / 0.55, -1.0, 1.0); rest = -lean - k * 0.55
	if absf(k - w.lean) > 0.01: w.lean = k; bend(w.n, k)
	w.n.transform = Transform3D(Basis(up.cross(f), up, f) * Basis(Vector3.BACK, rest) * Basis.from_scale(Vector3.ONE * w.size), w.pos + up * lift)

## choc avec le joueur. Deux corps de même poids : chacun reçoit la moitié de l'élan, le long de la ligne qui les relie.
## Renvoie la vitesse donnée au joueur (nulle s'il n'y a pas eu contact).
func bump(p: Vector3, v: Vector3) -> Vector3:
	_me = p
	if quiet: return Vector3.ZERO
	for w in who:
		if w.path < 0 or w.cool > 0.0 or w.pos.distance_squared_to(p) > 9.0 or absf(w.pos.y - p.y) > 1.5: continue
		var o := Vector3(p.x - w.pos.x, 0, p.z - w.pos.z)
		if o.length() > 0.75: continue
		var n := o.normalized() if o.length() > 0.02 else -v.normalized()
		var c: float = -(v - w.vel).dot(n)                 # vitesse à laquelle ils se rapprochent
		if c < 0.3: continue
		w.cool = 1.2
		var dv := n * (c * 0.56)
		w.vel -= dv
		if w.fall > 0.0: w.fv -= dv
		elif c > 5.0:
			var f := Vector3(sin(w.yaw), 0, cos(w.yaw)); var left := Vector3(f.z, 0, -f.x)
			w.fall = 1.0; w.ft = 0.0; w.calm = 0.0; w.fv = w.vel
			w.side = -1.0 if -n.dot(left) > 0.0 else 1.0; w.spin = clampf(-n.dot(f) * w.side * c * 0.16, -2.2, 2.2)
		else: w.shift = Vector2(-n.x, -n.z) * 0.15; w.slow = 0.6; w.sway = 1.0
		return dv
	return Vector3.ZERO
