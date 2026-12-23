## Snowpark (Apocalypse Park, au téléski Snow Park) : data/parc.json, écrit par tools/make_parc.py.
## Chaque table est une forme exacte : profil en long depuis la lèvre, demi-largeur, flancs. HeightField.height() la connaît, donc skis, traces, caméra et ombres suivent.
class_name Parc
extends Node3D

const FLANC := 1.15             # pente des flancs
const BORD := 0.4               # arrondi du bord
const PAS := 0.1                # finesse du profil (m)
const TON := {"bleue": Color(0.02, 0.20, 0.85), "rouge": Color(0.80, 0.02, 0.10), "noire": Color(0.03, 0.03, 0.05)}
var mods: Array = []            # {o, f, w, u0, u1, y: profil, wk, wl, gap, …}
var rails: Array = []           # {o, f, w, a, b, pts, hw, box, yaw, nom, len}
var axe := PackedVector2Array()
var demi := PackedFloat32Array()
var rect := Rect2()
var hf: HeightField
var poses := {}                 # pieds posés exprès dans le parc (portique, panneaux)
var _g := {}                    # case de 8 m -> modules
var _gr := {}                   # case de 8 m -> rails

func _init(h: HeightField) -> void:
	hf = h; var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/parc.json"))
	for q in j.axe: axe.append(Vector2(q[0], q[1]))
	for q in j.demi: demi.append(q)
	for m in j.modules:
		var f := Vector2(sin(m.yaw), cos(m.yaw)); var P: Array = m.P; var e := {"o": Vector2(m.x, m.z), "f": f, "w": Vector2(-f.y, f.x), "u0": float(P[0][0]), "u1": float(P[-1][0]), "wk": float(m.wk), "wl": float(m.wl), "gap": float(m.get("gap", 0.0)), "P": P, "kind": m.kind, "ligne": m.ligne, "yaw": float(m.yaw), "s": float(m.s)}
		var y := PackedFloat32Array(); var k := 0; var n := int((e.u1 - e.u0) / PAS) + 1
		for i in n:
			var u: float = e.u0 + i * PAS
			while k < P.size() - 2 and float(P[k + 1][0]) < u: k += 1
			y.append(lerpf(P[k][1], P[k + 1][1], clampf((u - P[k][0]) / maxf(0.001, P[k + 1][0] - P[k][0]), 0.0, 1.0)))
		e.y = y; mods.append(e); _index(_g, e, e.u0, e.u1, maxf(e.wk, e.wl) + 9.0)
		if m.has("rail"):
			var pts := PackedVector2Array(); for q in m.rail: pts.append(Vector2(q[0], q[1]))
			var r := {"o": e.o, "f": f, "w": e.w, "a": pts[0].x, "b": pts[-1].x, "pts": pts, "hw": float(m.w), "box": m.kind == "box", "yaw": float(m.yaw), "len": float(m.len), "ligne": m.ligne, "h": float(m.h)}
			rails.append(r); _index(_gr, r, -7.0, r.b, 1.6)

func _index(g: Dictionary, e: Dictionary, a: float, b: float, r: float) -> void:
	var u := a
	while u <= b + 4.0:
		var v := -r
		while v <= r + 3.9:
			var q: Vector2 = e.o + e.f * minf(u, b) + e.w * minf(v, r); var k := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
			if not g.has(k): g[k] = []
			if not g[k].has(e): g[k].append(e)
			rect = Rect2(q, Vector2.ZERO) if rect.size == Vector2.ZERO and mods.size() < 2 and rect.position == Vector2.ZERO else rect.expand(q)
			v += 4.0
		u += 4.0

static func _large(e: Dictionary, u: float) -> float: return lerpf(e.wk, e.wl, clampf(u / maxf(1.0, e.gap), 0.0, 1.0))
static func _chute(d: float) -> float: return 0.0 if d <= 0.0 else (0.5 * FLANC * d * d / BORD if d < BORD else FLANC * (d - 0.5 * BORD))

## hauteur du module le plus haut en ce point (-INF : aucun)
func h(x: float, z: float) -> float:
	var out := -INF
	for e in _g.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), []):
		var q := Vector2(x, z) - (e.o as Vector2); var u := q.dot(e.f)
		if u < e.u0 or u >= e.u1: continue
		out = maxf(out, _y(e, u) - _chute(absf(q.dot(e.w)) - _large(e, u)))
	return out

func _y(e: Dictionary, u: float) -> float:
	var y: PackedFloat32Array = e.y; var i: float = (u - e.u0) / PAS; var k := clampi(int(i), 0, y.size() - 2)
	return lerpf(y[k], y[k + 1], clampf(i - k, 0.0, 1.0))

## normale exacte du module sous (x, z) s'il dépasse de la neige à la hauteur g ; ZERO sinon. À la lèvre, elle ne regarde que l'élan : le saut part net.
func normal(x: float, z: float, g: float) -> Vector3:
	for e in _g.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), []):
		var q := Vector2(x, z) - (e.o as Vector2); var u := q.dot(e.f)
		if u < e.u0 or u >= e.u1: continue
		var v := q.dot(e.w); var d := absf(v) - _large(e, u)
		if _y(e, u) - _chute(d) < g - 0.03: continue
		var a := u - 0.45; var b := u + 0.45
		if u < 0.02 and b > -0.05: b = -0.05; a = minf(u, b) - 0.6
		elif u >= 0.02 and a < 0.75: a = 0.75; b = maxf(a, u) + 0.6
		var su := (_y(e, b) - _y(e, a)) / (b - a); var sv := 0.0 if d <= 0.0 else -signf(v) * FLANC * minf(1.0, d / BORD)
		return Vector3(-su * e.f.x - sv * e.w.x, 1.0, -su * e.f.y - sv * e.w.y).normalized()
	return Vector3.ZERO

## distance le long du parc et écart à l'axe (s, v) ; s = -1 en dehors
func where(p: Vector2) -> Vector2:
	if not rect.grow(160.0).has_point(p): return Vector2(-1, 0)
	var bd := 1e9; var o := Vector2(-1, 0)
	for i in axe.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, axe[i], axe[i + 1]); var d := c.distance_squared_to(p)
		if d < bd: bd = d; var t := (axe[i + 1] - axe[i]).normalized(); o = Vector2(i * 4.0 + axe[i].distance_to(c), (p - c).dot(Vector2(-t.y, t.x)))
	return o if sqrt(bd) < demi[clampi(int(o.x / 4.0), 0, demi.size() - 1)] + 5.0 else Vector2(-1, 0)

func rails_at(x: float, z: float) -> Array: return _gr.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), [])
static func rail_y(r: Dictionary, u: float) -> float:
	var p: PackedVector2Array = r.pts
	for i in p.size() - 1: if u <= p[i + 1].x or i == p.size() - 2: return lerpf(p[i].y, p[i + 1].y, clampf((u - p[i].x) / (p[i + 1].x - p[i].x), 0.0, 1.0))
	return p[0].y
static func rail_at(r: Dictionary, u: float) -> Vector3: var q: Vector2 = r.o + r.f * u; return Vector3(q.x, rail_y(r, u), q.y)

# ------------------------------------------------------------------ image
func build(tex: Dictionary, station: Station) -> void:
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/parc.gdshader"); sm.set_shader_parameter("sun_core", tex.sun_core)
	for e in mods:
		var mi := MeshInstance3D.new(); mi.mesh = _forme(e); mi.material_override = sm; mi.visibility_range_end = 2600.0; add_child(mi)
		var c: Color = TON[e.ligne]; mi.set_instance_shader_parameter("teinte", Vector3(c.r, c.g, c.b)); mi.set_instance_shader_parameter("cotes", Vector4(e.gap, e.u0, 1.0 if e.kind == "table" else 0.0, e.wk))
	var rm := ShaderMaterial.new(); rm.shader = load("res://shaders/rail.gdshader")
	for r in rails: var mi := MeshInstance3D.new(); mi.mesh = _barre(r); mi.material_override = rm; mi.visibility_range_end = 700.0; add_child(mi)
	_decor(station)

func _forme(e: Dictionary) -> ArrayMesh:
	var rows := []; var P: Array = e.P                       # au plus 1 m entre deux rangées
	for i in P.size() - 1:
		var a := Vector2(P[i][0], P[i][1]); var b := Vector2(P[i + 1][0], P[i + 1][1]); var n := maxi(1, ceili((b.x - a.x) / 1.0))
		for k in n: rows.append(a.lerp(b, float(k) / n))
	rows.append(Vector2(P[-1][0], P[-1][1]))
	var ang := PackedFloat32Array(); for i in rows.size() - 1: ang.append(atan2(rows[i + 1].y - rows[i].y, rows[i + 1].x - rows[i].x))
	var ve := PackedVector3Array(); var no := PackedVector3Array(); var uv := PackedVector2Array(); var u2 := PackedVector2Array(); var ix := PackedInt32Array(); var up := Vector3.UP
	var cols := [0.0, 0.13, 0.28, 0.4]                    # arrondi du bord, puis le flanc jusque sous la neige
	var row := func(p: Vector2, a: float) -> void:
		var w := _large(e, p.x); var f3 := Vector3(e.f.x, 0, e.f.y); var w3 := Vector3(e.w.x, 0, e.w.y); var nt := up * cos(a) - f3 * sin(a)
		for sd in [-1.0, 1.0]:
			var line := []
			for d in cols: line.append(d)
			var far := BORD; var q: Vector2 = e.o + e.f * p.x
			while far < 12.0 and p.y - _chute(far) > hf.base(q.x + e.w.x * sd * (w + far), q.y + e.w.y * sd * (w + far)) - 0.25: far += 0.5
			line.append(lerpf(BORD, far, 0.5)); line.append(far); line.push_front(-w)
			if sd < 0.0: line.reverse()
			for d in line:
				var v: float = sd * (w + d); var c: Vector2 = q + e.w * v; ve.append(Vector3(c.x, p.y - _chute(d), c.y))
				no.append((nt + w3 * sd * FLANC * clampf(d / BORD, 0.0, 1.0)).normalized()); uv.append(Vector2(v, p.x)); u2.append(Vector2(-d, 0.0))
	for i in rows.size() - 1:
		var a0 := ang[i]; var a1 := ang[i]
		if i > 0 and absf(ang[i - 1] - a0) < 0.35: a0 = (ang[i - 1] + a0) * 0.5
		if i < ang.size() - 1 and absf(ang[i + 1] - a1) < 0.35: a1 = (ang[i + 1] + a1) * 0.5
		var o := ve.size(); row.call(rows[i], a0); row.call(rows[i + 1], a1); var n := 14
		for k in n - 1:
			if k == 6: continue      # les deux moitiés se touchent au milieu
			ix.append_array(PackedInt32Array([o + k, o + n + k, o + k + 1, o + k + 1, o + n + k, o + n + k + 1]))
	var ar := []; ar.resize(Mesh.ARRAY_MAX); ar[Mesh.ARRAY_VERTEX] = ve; ar[Mesh.ARRAY_NORMAL] = no; ar[Mesh.ARRAY_TEX_UV] = uv; ar[Mesh.ARRAY_TEX_UV2] = u2; ar[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar); return m

## tube ou planche le long d'une ligne ; coupe = contour fermé (côté, haut), col.a : 1 = métal
func _long(st: SurfaceTool, line: Array, side: Vector3, coupe: Array, col: Color) -> void:
	var n := coupe.size(); var ring := []
	for i in line.size():
		var t: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized(); var up := side.cross(t).normalized()
		if up.y < 0.0: up = -up
		ring.append([line[i], up])
	for i in line.size() - 1:
		for k in n:
			var a: Vector2 = coupe[k]; var b: Vector2 = coupe[(k + 1) % n]; var nn := Vector2(b.y - a.y, a.x - b.x)
			if nn.dot((a + b) * 0.5) < 0.0: nn = -nn
			var q := func(j: int, c: Vector2) -> Vector3: return ring[j][0] + side * c.x + ring[j][1] * c.y
			var v := [q.call(i, a), q.call(i, b), q.call(i + 1, b), q.call(i + 1, a)]; var nr: Vector3 = (side * nn.x + ring[i][1] * nn.y).normalized()
			if n > 6: _face(st, v, [(side * a.x + ring[i][1] * a.y).normalized(), (side * b.x + ring[i][1] * b.y).normalized(), (side * b.x + ring[i + 1][1] * b.y).normalized(), (side * a.x + ring[i + 1][1] * a.y).normalized()], col)
			else: _face(st, v, [nr, nr, nr, nr], col)

func _face(st: SurfaceTool, v: Array, nr: Array, col: Color) -> void:
	var flip: bool = (v[1] - v[0]).cross(v[2] - v[0]).dot(nr[0]) > 0.0      # Godot : sens horaire vu de dehors
	for k in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]): st.set_color(col); st.set_normal(nr[k]); st.add_vertex(v[k])

func _barre(r: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var side := Vector3(r.w.x, 0, r.w.y); var line := []; var hw: float = r.hw; var tone: Color = TON[r.ligne]; var steel := Color(0.50, 0.53, 0.58, 1.0); var n := maxi(2, ceili((r.b - r.a) / 0.7))
	for i in n + 1: line.append(rail_at(r, lerpf(r.a, r.b, float(i) / n)))
	var disc := func(rad: float, m: int) -> Array: return range(m).map(func(i): return Vector2(cos(i * TAU / m), sin(i * TAU / m)) * rad)
	var f3 := Vector3(r.f.x, 0, r.f.y); var down := Vector3.UP
	if r.box:
		_long(st, line.map(func(p): return p - down * 0.02), side, [Vector2(-hw + 0.04, 0.02), Vector2(hw - 0.04, 0.02), Vector2(hw - 0.04, -0.02), Vector2(-hw + 0.04, -0.02)], Color(0.90, 0.92, 0.95, 0.0))      # dessus en plastique blanc
		for sd in [-1.0, 1.0]:
			_long(st, line.map(func(p): return p + side * sd * (hw - 0.03) - down * 0.025), side, disc.call(0.032, 8), steel)      # carres en acier
			var sides: Array = line.map(func(p): return p + side * sd * (hw - 0.02) - down * 0.17)
			_long(st, sides, side, [Vector2(-0.012, 0.12), Vector2(0.012, 0.12), Vector2(0.012, -0.12), Vector2(-0.012, -0.12)], Color(tone.r, tone.g, tone.b, 0.0))
			_long(st, line.map(func(p): return p + side * sd * (hw - 0.004) - down * 0.17), side, [Vector2(-0.004, 0.022), Vector2(0.004, 0.022), Vector2(0.004, -0.022), Vector2(-0.004, -0.022)], Color(0.92, 0.93, 0.95, 0.0))      # filet clair
	else:
		_long(st, line.map(func(p): return p - down * hw), side, disc.call(hw, 12), steel)
		_long(st, line.map(func(p): return p - down * (hw + 0.24)), side, disc.call(0.022, 8), Color(tone.r, tone.g, tone.b, 0.0))      # longeron peint
	for e in [[line[0], -1.0], [line[-1], 1.0]]:                # les bouts plongent dans la neige
		var a: Vector3 = e[0]; var g := hf.height(a.x, a.z); var bend := []
		for i in 7: var q := i / 6.0; bend.append(a - down * (hw if not r.box else 0.03) + f3 * e[1] * 0.42 * sin(q * PI * 0.5) - down * (a.y - g + 0.3) * (1.0 - cos(q * PI * 0.5)))
		if e[1] < 0.0: bend.reverse()
		for sd in ([-1.0, 1.0] if r.box else [0.0]): _long(st, bend.map(func(p): return p + side * sd * (hw - 0.03)), side, disc.call(0.032 if r.box else hw, 10), steel)
	var u: float = r.a + 0.5
	while u < r.b:                                              # pieds, avec platine
		var p := rail_at(r, u); var g := minf(hf.height(p.x, p.z), p.y)
		for sd in [-1.0, 1.0]:
			var top: Vector3 = p - down * 0.10 + side * sd * (hw * 0.75 if r.box else 0.02); var foot: Vector3 = Vector3(p.x, g - 0.15, p.z) + side * sd * (hw * 0.75 if r.box else 0.20)
			_long(st, [top, foot], f3, [Vector2(-0.03, 0.02), Vector2(0.03, 0.02), Vector2(0.03, -0.02), Vector2(-0.03, -0.02)], Color(0.16, 0.17, 0.20, 0.5))
		u += 2.2
	return st.commit()

## point du parc : s le long de l'axe, v vers la droite en descendant
func at(s: float, v := 0.0) -> Vector3:
	var i := clampi(int(s / 4.0), 0, axe.size() - 2); var d := (axe[i + 1] - axe[i]).normalized(); var q := axe[i] + d * (s - i * 4.0) + Vector2(-d.y, d.x) * v
	return Vector3(q.x, hf.height(q.x, q.y), q.y)
func yaw_at(s: float) -> float: var i := clampi(int(s / 4.0), 0, axe.size() - 2); var d := axe[i + 1] - axe[i]; return atan2(d.x, d.y)

## portique d'entrée, panneaux des trois lignes, voiles le long des sauts
func _decor(station: Station) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var noir := Color(0.035, 0.035, 0.045); var blanc := Color(0.90, 0.91, 0.93)
	var rond := func(r: float) -> Array: return range(8).map(func(i): return Vector2(cos(i * TAU / 8.0), sin(i * TAU / 8.0)) * r)
	var yaw := yaw_at(58.0); var f := Vector3(sin(yaw), 0, cos(yaw)); var w := Vector3(-f.z, 0, f.x)
	for k in 3:                                                 # trois arceaux, comme le tunnel d'entrée du vrai parc
		var o := at(54.0 + k * 4.0); var line := []; var R := 7.6
		for i in 25: var a := PI * i / 24.0; line.append(o + w * cos(a) * R + Vector3.UP * (sin(a) * 6.2 - (0.5 if i == 0 or i == 24 else 0.0)))
		for i in 24:
			var a: Vector3 = line[i]; var b: Vector3 = line[i + 1]; var t := (b - a).normalized(); var out := t.cross(f).normalized(); var c: Color = [TON.bleue, blanc, TON.rouge][k] if i % 6 == 3 else noir
			for e in [[0.17, 0.0, f], [-0.17, 0.0, -f], [0.0, 0.14, out], [0.0, -0.14, -out]]:
				var n: Vector3 = e[2]; var side: Vector3 = f * 0.17 if e[0] == 0.0 else out * 0.14
				_face(st, [a + n * (absf(e[0]) + absf(e[1])) - side, b + n * (absf(e[0]) + absf(e[1])) - side, b + n * (absf(e[0]) + absf(e[1])) + side, a + n * (absf(e[0]) + absf(e[1])) + side], [n, n, n, n], c)
		for sd in [-1.0, 1.0]: _pied(station, o + w * sd * R)
	var c0 := at(54.0) + Vector3.UP * 5.05 - f * 0.12           # bandeau
	_plaque(st, c0, w, -f, 3.6, 0.62, noir); station._text("SNOWPARK", c0 - f * 0.07, atan2(-f.x, -f.z), 0.0125, 260.0, Color.WHITE)
	for l in [["bleue", 25.0, "BLEUE", "petits sauts  ·  box"], ["rouge", 1.0, "ROUGE", "sauts de 13 à 15 m"], ["noire", -24.0, "NOIRE", "sauts de 19 à 23 m"]]:
		var o := at(142.0, l[1] + 8.5); var y := yaw_at(142.0); var g := Vector3(sin(y), 0, cos(y)); var r := Vector3(-g.z, 0, g.x)
		for sd in [-1.0, 1.0]: _long(st, [o + r * sd * 0.95 + Vector3.UP * 2.3, o + r * sd * 0.95 - Vector3.UP * 0.3], g, rond.call(0.045), noir)
		var c := o + Vector3.UP * 1.85; _plaque(st, c, r, -g, 1.15, 0.50, TON[l[0]]); _pied(station, o)
		station._text(l[2], c - g * 0.07 + Vector3.UP * 0.13, atan2(-g.x, -g.z), 0.0062, 160.0, Color.WHITE); station._text(l[3], c - g * 0.07 - Vector3.UP * 0.24, atan2(-g.x, -g.z), 0.0030, 70.0, Color.WHITE)
	for e in mods:                                              # deux voiles à la lèvre de chaque table, une à l'entrée de chaque rail
		var big: bool = e.kind == "table"; var g := Vector3(e.f.x, 0, e.f.y); var r := Vector3(e.w.x, 0, e.w.y)
		for sd in ([-1.0, 1.0] if big else [1.0]):
			var q: Vector2 = e.o + e.f * (-1.5 if big else -4.0) + e.w * sd * (e.wk + (6.0 if big else 2.2)); _voile(st, Vector3(q.x, hf.height(q.x, q.y), q.y), g, r, 3.4 if big else 2.0, TON[e.ligne], rond)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = station.mat; mi.visibility_range_end = 900.0; add_child(mi)

func _plaque(st: SurfaceTool, c: Vector3, r: Vector3, n: Vector3, hw: float, hh: float, col: Color) -> void:
	var u := Vector3.UP
	for e in [[n, r * hw, u * hh, 0.05], [-n, r * hw, u * hh, 0.05], [u, r * hw, n * 0.05, hh], [-u, r * hw, n * 0.05, hh], [r, n * 0.05, u * hh, hw], [-r, n * 0.05, u * hh, hw]]:
		var o: Vector3 = c + e[0] * e[3]; _face(st, [o - e[1] - e[2], o + e[1] - e[2], o + e[1] + e[2], o - e[1] + e[2]], [e[0], e[0], e[0], e[0]], col)

## voile sur mât courbé, une face de chaque côté
func _voile(st: SurfaceTool, o: Vector3, g: Vector3, r: Vector3, h: float, col: Color, rond: Callable) -> void:
	var mast := []; for i in 9: var t := i / 8.0; mast.append(o + Vector3.UP * (h * t - 0.3 * (1.0 - t)) + r * h * 0.16 * pow(t, 4.0))
	_long(st, mast, g, rond.call(0.022), Color(0.10, 0.10, 0.12))
	for i in range(2, 8):
		var wa := h * 0.19 * (1.0 - pow(maxf(0.0, (i - 5) / 3.0), 2.0)); var wb := h * 0.19 * (1.0 - pow(maxf(0.0, (i - 4) / 3.0), 2.0)); var a: Vector3 = mast[i]; var b: Vector3 = mast[i + 1]; var c := col if i != 4 else Color(0.90, 0.91, 0.93)
		for s in [-1.0, 1.0]: _face(st, [a, b, b + r * maxf(0.02, wb) + g * 0.03 * sin(i * 1.7), a + r * maxf(0.02, wa) + g * 0.03 * sin(i * 1.7 - 1.7)], [g * s, g * s, g * s, g * s], c)

## obstacle matelassé
func _pied(station: Station, p: Vector3) -> void:
	var q := Vector2(p.x, p.z); var k := Vector2i(floori(q.x / 16.0), floori(q.y / 16.0))
	if not station.pylons.has(k): station.pylons[k] = []
	station.pylons[k].append(q); station.pads[q] = true; poses[q] = true
