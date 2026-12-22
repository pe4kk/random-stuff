## Autres skieurs : descendent les vraies pistes autour du joueur en enchaînant des virages.
class_name Crowd
extends Node3D

const COUNT := 24
# skieurs en même temps autour du joueur, au plus, par couleur de piste : du monde sur les vertes et bleues, peu sur les rouges, presque personne sur les noires
const MOST := {"novice": 24, "easy": 24, "intermediate": 8, "advanced": 2, "expert": 2, "freeride": 2}
var hf: HeightField
var paths: Array = []           # {pts, cum, len}
var who: Array = []
var quiet := false              # pendant le slalom : personne sur Cachette
var _mine := []                 # [tronçon, distance] du joueur
var _mine_t := 0.0
var _me := Vector3.ZERO
var _turn := 0
var _trees := PackedInt32Array()   # sapins proches de la coupe en cours
var station_: Station
var _rng := RandomNumberGenerator.new()

func _init(features: Dictionary, h: HeightField, mask: Mask, station: Station) -> void:
	hf = h; _rng.seed = 5; station_ = station
	for p in features["pistes"]:
		if p.get("area", false): continue
		var pts := PackedVector2Array()
		for q in p["pts"]:
			if hf.inside(q[0], q[1], 80.0): pts.append(Vector2(q[0], q[1]))
		if pts.size() < 2: continue
		if hf.height(pts[0].x, pts[0].y) < hf.height(pts[-1].x, pts[-1].y): pts.reverse()
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()): cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		var box := Rect2(pts[0], Vector2.ZERO)
		for q in pts: box = box.expand(q)
		if cum[-1] > 200.0: paths.append({"box": box.grow(36.0), "pts": pts, "cum": cum, "len": cum[-1], "name": String(p["name"]), "kind": _kind(p["diff"])})
	for i in COUNT:
		var mi := MeshInstance3D.new()
		mi.mesh = station.kit["Skieur%d" % (i % 4)]; mi.material_override = station.mat; mi.visibility_range_end = 900.0
		add_child(mi)
		who.append({"n": mi, "path": -1, "s": 0.0, "v": 0.0, "amp": 0.0, "wl": 1.0, "off": 0.0, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "fall": 0.0, "yaw": 0.0,
			"ft": 0.0, "fv": Vector3.ZERO, "calm": 0.0, "side": 1.0, "spin": 0.0, "lean0": 0.0, "cool": 0.0, "wait": 0.0, "slow": 1.0, "sway": 0.0, "shift": Vector2.ZERO, "acc": 0.0, "glide": Vector3.ZERO})

## largeur libre à gauche et à droite de l'axe, tous les 4 m : les autres skieurs contournent sapins, rochers, murs et pylônes
var forest: Forest
var solids: Solids
func _free(path: Dictionary, s: float) -> Vector2:
	var k := int(s / 4.0)
	if not path.has("lim"): path.lim = {}
	if not path.lim.has(k):
		var a := _at(path, k * 4.0); _trees = forest.around(a[0], 14.5) if forest != null else PackedInt32Array(); var side := Vector2(-a[1].y, a[1].x); var out := Vector2.ZERO
		for sg in 2:
			var d := 0.0; var dir := -1.0 if sg == 0 else 1.0
			while d < 12.0 and _clear(a[0] + side * dir * (d + 0.5)): d += 0.5
			out[sg] = maxf(0.0, d - 0.6) * dir
		if out == Vector2.ZERO:                    # l'axe lui-même est encombré : on passe du côté libre le plus proche
			for n in range(1, 24):
				var d := n * 0.5
				if _clear(a[0] + side * d): out = Vector2(d + 0.4, d + 0.9); break
				if _clear(a[0] - side * d): out = Vector2(-d - 0.9, -d - 0.4); break
		path.lim[k] = out
	return path.lim[k]

## passage commun aux points voisins
func _tight(p: Dictionary, i: float) -> Vector2:
	if not p.has("pass"): p["pass"] = {}
	if p["pass"].has(i): return p["pass"][i]
	var l := _free(p, clampf(i * 4.0, 0.0, p.len))
	for n: float in [-1.0, 1.0, 2.0]:
		var f := _free(p, clampf((i + n) * 4.0, 0.0, p.len))
		if f.x <= l.y and f.y >= l.x: l = Vector2(maxf(l.x, f.x), minf(l.y, f.y))
	p["pass"][i] = l
	return l

func _clear(q: Vector2) -> bool:
	if forest == null: return true
	for id in _trees:
		var r := forest.rs[id] + 0.7
		if absf(forest.xs[id] - q.x) < r and Vector2(forest.xs[id] - q.x, forest.zs[id] - q.y).length() < r: return false
	if not solids.near(q.x, q.y) and not solids.boxes.has(Solids._k(q.x, q.y)): return station_.pylon(q, 0.8).is_empty()      # ni roche, ni mur, ni cabane dans ce carré : restent les pylônes
	var y := hf.height(q.x, q.y)
	return solids.rocks.probe(Vector3(q.x, y + 0.7, q.y), 0.7) == Vector3.ZERO and solids.wall(q, 0.8, y + 0.2, y + 1.7).is_empty()

func _at(path: Dictionary, s: float) -> Array:
	var i := clampi(path.cum.bsearch(s) - 1, 0, path.pts.size() - 2)
	var a: Vector2 = path.pts[i]; var b: Vector2 = path.pts[i + 1]
	return [a.lerp(b, clampf((s - path.cum[i]) / maxf(0.01, path.cum[i + 1] - path.cum[i]), 0.0, 1.0)), (b - a).normalized()]

static func _kind(d: String) -> String: return {"novice": "easy", "expert": "advanced", "freeride": "advanced"}.get(d, d)

func _room(k: int) -> bool:
	var n := 0; var kind: String = paths[k].kind
	for w in who:
		if w.path >= 0 and paths[w.path].kind == kind: n += 1
	return n < int(MOST.get(kind, 2))

func _respawn(w: Dictionary, me: Vector3, first: bool) -> void:
	w.path = -1; w.wait = 1.0
	var idx := who.find(w)
	if idx % 3 != 0 and _rng.randf() < 0.8:      # petits groupes : deux amis suivent le premier
		var l: Dictionary = who[idx - idx % 3]
		if l.path >= 0 and _room(l.path):
			var gs: float = l.s + _rng.randf_range(5.0, 11.0) * (1.0 if idx % 3 == 1 else -1.0)
			if gs > 5.0 and gs < paths[l.path].len - 40.0 and _at(paths[l.path], gs)[0].distance_to(Vector2(me.x, me.z)) > (25.0 if first else 100.0):
				w.path = l.path; w.s = gs; w.v = l.v; w.amp = l.amp; w.wl = l.wl; w.off = l.off + _rng.randf_range(-3.0, 3.0); w.fall = 0.0; w.slow = 1.0; w.shift = Vector2.ZERO; w.n.visible = true; return
	var ahead := not _mine.is_empty() and _rng.randf() < 0.6
	for tries in 12:
		var k := _rng.randi() % paths.size()
		var s: float = _rng.randf() * (paths[k].len - 60.0)
		if ahead and tries < 6:                  # devant, sur la même piste : on les rattrape
			k = _mine[0]; s = _mine[1] + _rng.randf_range(28.0 if first else 105.0, 210.0)
			if s > paths[k].len - 40.0: continue
		if (quiet and paths[k].name == "Cachette") or not _room(k): continue
		var q: Vector2 = _at(paths[k], s)[0]
		var d := q.distance_to(Vector2(me.x, me.z))
		if d > (25.0 if first else 100.0) and d < 450.0:
			w.path = k; w.s = s; w.v = _rng.randf_range(6.5, 13.5); w.amp = _rng.randf_range(2.0, 6.0); w.wl = _rng.randf_range(26.0, 46.0); w.off = _rng.randf_range(-4.0, 4.0); w.fall = 0.0; w.slow = 1.0; w.shift = Vector2.ZERO
			w.n.visible = true; return
	w.path = -1; w.n.visible = false

## tronçon de piste où se trouve le joueur (recalculé deux fois par seconde)
func _locate(me: Vector3) -> void:
	_mine = []; var bd := 35.0; var q := Vector2(me.x, me.z)
	for k in paths.size():
		if not (paths[k].box as Rect2).has_point(q): continue
		var pts: PackedVector2Array = paths[k].pts
		for i in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])
			var d := c.distance_to(q)
			if d < bd: bd = d; _mine = [k, paths[k].cum[i] + c.distance_to(pts[i])]

func update(dt: float, me: Vector3) -> void:
	_me = me
	_mine_t -= dt
	if _mine_t <= 0.0: _mine_t = 0.5; _locate(me)
	# à plus de 45 m : calcul complet 60 fois par seconde (chacun son tour), simple glissade entre deux
	_turn += 1; var every := clampi(int(0.0167 / dt + 0.1), 1, 8) if dt > 0.0 else 1
	for i in who.size():
		var w: Dictionary = who[i]
		w.wait -= dt; w.acc += dt
		if (_turn + i) % every != 0 and w.path >= 0 and w.fall <= 0.0 and w.pos.distance_squared_to(me) > 2025.0:
			w.n.position += w.glide * dt; continue
		var full: float = w.acc; var was: Vector3 = w.pos; w.acc = 0.0
		_one(w, full, me)
		w.glide = (w.pos - was) / full if full > 0.0 and w.path >= 0 and w.pos.distance_squared_to(was) < 4.0 else Vector3.ZERO

func _one(w: Dictionary, dt: float, me: Vector3) -> void:
	if (w.path < 0 and w.wait <= 0.0) or w.path >= 0 and (w.pos.distance_to(me) > 480.0 or (quiet and paths[w.path].name == "Cachette")): _respawn(w, me, w.pos == Vector3.ZERO)
	if w.path < 0: return
	w.cool = maxf(0.0, w.cool - dt)
	if w.fall > 0.0: _tumble(w, dt); return
	var p: Dictionary = paths[w.path]
	w.slow = minf(1.0, w.slow + dt / 2.5); w.sway = maxf(0.0, w.sway - dt); w.shift *= exp(-dt * 0.8)
	w.s += w.v * dt * maxf(0.12, w.slow)
	if w.s > p.len - 5.0: w.path = -1; return
	var a := _line(p, w); var q: Vector2 = a[0] + w.shift; var fwd: Vector2 = a[1]; var ph: float = a[2]
	var mv: Vector2 = q - Vector2(w.pos.x, w.pos.z); var most: float = 1.8 * w.v * dt + 0.01      # il s'écarte d'un obstacle en glissant, sans à-coup
	if dt > 0.0 and mv.length() > most and mv.length() < 4.0: var cut := mv * (1.0 - most / mv.length()); q -= cut; w.shift -= cut
	w.vel = Vector3(fwd.x, 0, fwd.y) * w.v * w.slow; w.pos = Vector3(q.x, hf.height(q.x, q.y), q.y)
	var up := hf.normal(q.x, q.y, 1.5)
	var f := Vector3(fwd.x, 0, fwd.y); f = (f - up * f.dot(up)).normalized()
	var want := atan2(f.x, f.z)
	w.yaw = lerp_angle(w.yaw, want, minf(1.0, dt * 5.0)) if dt > 0.0 else want
	w.lean0 = sin(ph) * 0.32 * clampf(w.v / 10.0, 0.4, 1.0) * w.slow + sin(w.sway * 11.0) * 0.4 * w.sway
	_stand(w, up, w.lean0, 0.02)

## chute sur le côté : il bascule autour de ses skis, glisse, s'arrête, puis se relève et rejoint sa trace
func _tumble(w: Dictionary, dt: float) -> void:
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
		w.fall = 0.0; var p: Dictionary = paths[w.path]; w.s = clampf(w.s + _along(p, w), 0.0, p.len)
		w.shift = Vector2(w.pos.x, w.pos.z) - _line(p, w)[0]; w.slow = 0.0

func _along(p: Dictionary, w: Dictionary) -> float:
	var a := _at(p, w.s); return (Vector2(w.pos.x, w.pos.z) - (a[0] as Vector2)).dot(a[1])

## trace en virages : [point, direction, phase]
func _line(p: Dictionary, w: Dictionary) -> Array:
	var a := _at(p, w.s)                              # direction prise sur 16 m : elle tourne sans à-coup aux angles du tracé
	var dir: Vector2 = (_at(p, minf(w.s + 8.0, p.len))[0] - _at(p, maxf(w.s - 8.0, 0.0))[0]).normalized(); var side := Vector2(-dir.y, dir.x); var ph: float = w.s / w.wl * TAU
	var fade := clampf(minf(w.s, p.len - w.s) / 25.0, 0.0, 1.0)
	var u: float = (sin(ph) * w.amp + w.off) * fade; var k := w.s as float / 4.0; var i := floorf(k)
	var l := _tight(p, i).lerp(_tight(p, i + 1.0), k - i)          # interpolé : la trace s'écarte en douceur
	return [a[0] + side * clampf(u, l.x, l.y), (dir + side * (cos(ph) * w.amp * TAU / w.wl)).normalized(), ph]

func _stand(w: Dictionary, up: Vector3, lean: float, lift: float) -> void:
	var f := Vector3(sin(w.yaw), 0, cos(w.yaw)); f = (f - up * f.dot(up)).normalized()
	w.n.transform = Transform3D(Basis(up.cross(f), up, f) * Basis(Vector3.BACK, -lean), w.pos + up * lift)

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
