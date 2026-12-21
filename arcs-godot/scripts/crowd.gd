## Autres skieurs : descendent les vraies pistes autour du joueur en enchaînant des virages.
class_name Crowd
extends Node3D

const COUNT := 34
var hf: HeightField
var paths: Array = []           # {pts, cum, len}
var who: Array = []
var quiet := false              # pendant le slalom : personne sur Cachette
var _mine := []                 # [tronçon, distance] du joueur
var _mine_t := 0.0
var _rng := RandomNumberGenerator.new()

func _init(features: Dictionary, h: HeightField, mask: Mask, station: Station) -> void:
	hf = h; _rng.seed = 5
	for p in features["pistes"]:
		if p.get("area", false): continue
		var pts := PackedVector2Array()
		for q in p["pts"]:
			if hf.inside(q[0], q[1], 80.0): pts.append(Vector2(q[0], q[1]))
		if pts.size() < 2: continue
		if hf.height(pts[0].x, pts[0].y) < hf.height(pts[-1].x, pts[-1].y): pts.reverse()
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()): cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		if cum[-1] > 200.0: paths.append({"pts": pts, "cum": cum, "len": cum[-1], "name": String(p["name"])})
	for i in COUNT:
		var mi := MeshInstance3D.new()
		mi.mesh = station.kit["Skieur%d" % (i % 4)]; mi.material_override = station.mat; mi.visibility_range_end = 900.0
		add_child(mi)
		who.append({"n": mi, "path": -1, "s": 0.0, "v": 0.0, "amp": 0.0, "wl": 1.0, "off": 0.0, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "fall": 0.0, "yaw": 0.0})

func _at(path: Dictionary, s: float) -> Array:
	var i := clampi(path.cum.bsearch(s) - 1, 0, path.pts.size() - 2)
	var a: Vector2 = path.pts[i]; var b: Vector2 = path.pts[i + 1]
	return [a.lerp(b, clampf((s - path.cum[i]) / maxf(0.01, path.cum[i + 1] - path.cum[i]), 0.0, 1.0)), (b - a).normalized()]

func _respawn(w: Dictionary, me: Vector3, first: bool) -> void:
	var idx := who.find(w)
	if idx % 3 != 0 and _rng.randf() < 0.8:      # petits groupes : deux amis suivent le premier
		var l: Dictionary = who[idx - idx % 3]
		if l.path >= 0:
			var gs: float = l.s + _rng.randf_range(5.0, 11.0) * (1.0 if idx % 3 == 1 else -1.0)
			if gs > 5.0 and gs < paths[l.path].len - 40.0 and _at(paths[l.path], gs)[0].distance_to(Vector2(me.x, me.z)) > (25.0 if first else 100.0):
				w.path = l.path; w.s = gs; w.v = l.v; w.amp = l.amp; w.wl = l.wl; w.off = l.off + _rng.randf_range(-3.0, 3.0); w.fall = 0.0; w.n.visible = true; return
	var ahead := not _mine.is_empty() and _rng.randf() < 0.6
	for tries in 12:
		var k := _rng.randi() % paths.size()
		var s: float = _rng.randf() * (paths[k].len - 60.0)
		if ahead and tries < 6:                  # devant, sur la même piste : on les rattrape
			k = _mine[0]; s = _mine[1] + _rng.randf_range(28.0 if first else 105.0, 210.0)
			if s > paths[k].len - 40.0: continue
		if quiet and paths[k].name == "Cachette": continue
		var q: Vector2 = _at(paths[k], s)[0]
		var d := q.distance_to(Vector2(me.x, me.z))
		if d > (25.0 if first else 100.0) and d < 450.0:
			w.path = k; w.s = s; w.v = _rng.randf_range(6.5, 13.5); w.amp = _rng.randf_range(2.0, 6.0); w.wl = _rng.randf_range(26.0, 46.0); w.off = _rng.randf_range(-4.0, 4.0); w.fall = 0.0
			w.n.visible = true; return
	w.path = -1; w.n.visible = false

## tronçon de piste où se trouve le joueur (recalculé deux fois par seconde)
func _locate(me: Vector3) -> void:
	_mine = []; var bd := 35.0; var q := Vector2(me.x, me.z)
	for k in paths.size():
		var pts: PackedVector2Array = paths[k].pts
		for i in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])
			var d := c.distance_to(q)
			if d < bd: bd = d; _mine = [k, paths[k].cum[i] + c.distance_to(pts[i])]

func update(dt: float, me: Vector3) -> void:
	_mine_t -= dt
	if _mine_t <= 0.0: _mine_t = 0.5; _locate(me)
	for w in who:
		if w.path < 0 or w.pos.distance_to(me) > 480.0 or (quiet and paths[w.path].name == "Cachette"): _respawn(w, me, w.pos == Vector3.ZERO)
		if w.path < 0: continue
		if w.fall > 0.0:
			w.fall -= dt
			if w.fall <= 0.0: w.path = -1
			continue
		var p: Dictionary = paths[w.path]
		w.s += w.v * dt
		if w.s > p.len - 5.0: w.path = -1; continue
		var a := _at(p, w.s)
		var b := _at(p, minf(w.s + 6.0, p.len))
		var dir: Vector2 = (a[1] + b[1]).normalized()
		var side := Vector2(-dir.y, dir.x)
		var ph: float = w.s / w.wl * TAU
		var fade := clampf(minf(w.s, p.len - w.s) / 25.0, 0.0, 1.0)
		var q: Vector2 = a[0] + side * (sin(ph) * w.amp + w.off) * fade
		var turn: float = cos(ph) * w.amp * TAU / w.wl
		var fwd := (dir + side * turn).normalized()
		var pos := Vector3(q.x, hf.height(q.x, q.y), q.y)
		w.vel = Vector3(fwd.x, 0, fwd.y) * w.v; w.pos = pos
		var up := hf.normal(q.x, q.y, 1.5)
		var f := Vector3(fwd.x, 0, fwd.y); f = (f - up * f.dot(up)).normalized()
		var want := atan2(f.x, f.z)
		w.yaw = lerp_angle(w.yaw, want, minf(1.0, dt * 5.0)) if dt > 0.0 else want
		f = Vector3(sin(w.yaw), 0, cos(w.yaw)); f = (f - up * f.dot(up)).normalized()
		var lean: float = sin(ph) * 0.32 * clampf(w.v / 10.0, 0.4, 1.0)
		w.n.transform = Transform3D(Basis(up.cross(f), up, f) * Basis(Vector3.BACK, -lean), pos + up * 0.02)

## choc avec le joueur : l'autre tombe aussi ; renvoie la vitesse du choc
func bump(p: Vector3, v: Vector3) -> float:
	if quiet: return 0.0
	for w in who:
		if w.path < 0 or w.fall > 0.0: continue
		if absf(w.pos.x - p.x) < 0.75 and absf(w.pos.z - p.z) < 0.75 and absf(w.pos.y - p.y) < 1.5:
			var r: float = (v - w.vel).length()
			w.fall = 4.0
			w.n.transform = w.n.transform * Transform3D(Basis(Vector3.BACK, 1.45), Vector3(0, 0.2, 0))
			return r
	return 0.0
