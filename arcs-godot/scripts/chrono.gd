## Chrono par piste : une ligne verte peinte en haut, un damier en bas. Rien n'arrête le jeu : le panneau dit quelle piste est chronométrée.
class_name Chrono
extends Node3D

const SAVE := "user://chronos.json"
const LEAVE := 42.0                     # au-delà de cette distance de l'axe pendant 2,5 s, on n'est plus sur la piste
const NO_RACE := ["Ski tranquille"]
var lines: Array = []                   # {name, diff, p: points tous les 6 m, s0, s1, a: [centre, sens, demi-largeur] du départ, b: idem de l'arrivée}
var live: Array = []                    # chronos en cours (deux pistes peuvent se suivre ou se croiser) ; le dernier lancé est affiché
var best := {}
var save := true
var shown := {}                         # ce que le panneau affiche : {title, time, info, k (avancement ou -1), col, hot}
var _hold := 0.0
var _prev := Vector2.INF
var hf: HeightField
var mask: Mask
var sounds: Array[String] = []

func _init(features: Dictionary, h: HeightField, m: Mask, st: Station, font: Font, spawns: Array) -> void:
	hf = h; mask = m
	if FileAccess.file_exists(SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if j is Dictionary: best = j
	var by := {}
	for p in features["pistes"]:
		if p.get("area", false) or str(p["name"]) == "": continue
		var q := PackedVector2Array(); for e in p["pts"]: q.append(Vector2(e[0], e[1]))
		if not by.has(p["name"]): by[p["name"]] = []
		by[p["name"]].append([q, p["diff"]])
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES); var flags := []
	for nm in by:
		var l := _line(nm, by[nm], spawns)
		if l.is_empty(): continue
		lines.append(l)
		paint(tool, hf, l.a, false); paint(tool, hf, l.b, true)
		for e in [[l.a, Color(0.05, 0.62, 0.22), "DÉPART CHRONO\n" + nm], [l.b, Color(0.03, 0.03, 0.04), "ARRIVÉE\n" + nm]]:
			var d: Vector2 = e[0][1]; var side := Vector2(-d.y, d.x); var face := atan2(-d.x, -d.y)
			for sd in [-1.0, 1.0]:
				var q: Vector2 = e[0][0] + side * sd * (float(e[0][2]) + 0.8)
				flags.append([Transform3D(Basis(Vector3.UP, face + (PI if sd < 0.0 else 0.0)).scaled(Vector3.ONE * 1.6), Vector3(q.x, hf.height(q.x, q.y), q.y)), e[1]])
			var t := Label3D.new(); t.text = e[2]; t.font = font; t.font_size = 64; t.pixel_size = 0.011; t.outline_size = 10; t.modulate = Color.WHITE; t.outline_modulate = e[1]; t.visibility_range_end = 65.0; t.double_sided = false
			var o: Vector2 = e[0][0] + side * (float(e[0][2]) + 1.6); t.position = Vector3(o.x, hf.height(o.x, o.y) + 2.7, o.y); t.rotation.y = face; add_child(t)
	st._many("Fanion", flags, 420.0, self, false)
	var mi := MeshInstance3D.new(); mi.mesh = tool.commit(); mi.material_override = st.mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)

## bande peinte en travers de la piste : verte au départ, damier à l'arrivée
static func paint(tool: SurfaceTool, h: HeightField, e: Array, finish: bool) -> void:
	var o: Vector2 = e[0]; var f: Vector2 = e[1]; var w := Vector2(-f.y, f.x); var n := maxi(8, roundi(float(e[2]) * 2.0 / 0.8)); var step := float(e[2]) * 2.0 / n
	for r in (2 if finish else 1):
		var th := 0.8 if finish else 1.4
		for i in n:
			var col := Color(0.04, 0.62, 0.22) if not finish else (Color(0.02, 0.02, 0.025) if (i + r) % 2 == 0 else Color(0.95, 0.95, 0.97)); var v := []
			for c in [[i, 0.0], [i + 1, 0.0], [i + 1, th], [i, th]]:
				var q: Vector2 = o + w * (c[0] * step - float(e[2])) + f * (r * th + c[1]); v.append(Vector3(q.x, h.height(q.x, q.y) + 0.07, q.y))
			for k in [0, 2, 1, 0, 3, 2]: tool.set_color(col); tool.set_normal(Vector3.UP); tool.add_vertex(v[k])

## tronçons du même nom mis bout à bout (la plus longue descente), puis place des deux lignes
func _line(nm: String, segs: Array, spawns: Array) -> Dictionary:
	var top := []; var bl := 0.0
	for i in segs.size():
		var c := _chain(segs, i, []); var ln := 0.0
		for k in c: ln += _len(segs[k][0])
		if ln > bl: bl = ln; top = c
	var raw := PackedVector2Array()
	for k in top: raw.append_array(segs[k][0])
	if raw.size() < 2: return {}
	if hf.inside(raw[0].x, raw[0].y) and hf.inside(raw[-1].x, raw[-1].y) and hf.height(raw[0].x, raw[0].y) < hf.height(raw[-1].x, raw[-1].y): raw.reverse()
	var cv := Curve2D.new(); for q in raw: cv.add_point(q)
	var p := PackedVector2Array(); var total := cv.get_baked_length(); var i0 := -1; var best_p := PackedVector2Array()
	for i in int(total / 6.0) + 1:                                             # plus long morceau à l'intérieur du terrain
		var q := cv.sample_baked(i * 6.0)
		if hf.inside(q.x, q.y, 95.0): p.append(q)
		else: p = PackedVector2Array()
		if p.size() > best_p.size(): best_p = p.duplicate()
	p = best_p
	if p.size() < 50: return {}
	var k0 := clampi(int(p.size() * 0.05), 3, 9); var k1 := p.size() - 3
	for s in spawns:                                                            # un départ tout prêt doit se trouver avant la ligne
		for k in int(p.size() * 0.3):
			if p[k].distance_to(s) < 14.0: k0 = maxi(k0, k + 5)
	while k1 > k0 + 30 and not _clear(p, k1): k1 -= 1
	while k1 > k0 + 30 and hf.height(p[k1 - 4].x, p[k1 - 4].y) - hf.height(p[k1].x, p[k1].y) < 24.0 * 0.06: k1 -= 1      # pas d'arrivée au bout d'un replat
	if (k1 - k0) * 6 < 240 or hf.height(p[k0].x, p[k0].y) - hf.height(p[k1].x, p[k1].y) < 30.0: return {}
	var a := _gate(p, k0); var b := _gate(p, k1)
	if float(a[2]) < 6.0 or nm in NO_RACE: return {}                             # route forestière, espace débutants
	return {"name": nm, "diff": segs[top[0]][1], "p": p, "s0": k0, "s1": k1, "a": a, "b": b}

## endroit droit, sans bâtiment dans les 45 m qui suivent
func _clear(p: PackedVector2Array, k: int) -> bool:
	var a := (p[k] - p[k - 7]).normalized(); var b := (p[mini(k + 2, p.size() - 1)] - p[k - 2]).normalized()
	if a.dot(b) < 0.95: return false
	for q in [0.0, 12.0, 24.0, 36.0, 45.0]:
		for w in [-6.0, 0.0, 6.0]:
			var c: Vector2 = p[k] + b * float(q) + Vector2(-b.y, b.x) * float(w)
			if mask.building(c.x, c.y) > 0.05: return false
	return true

func _len(q: PackedVector2Array) -> float:
	var l := 0.0
	for i in q.size() - 1: l += q[i].distance_to(q[i + 1])
	return l

func _chain(segs: Array, i: int, seen: Array) -> Array:
	var out := [i]; var bl := 0.0; var e: Vector2 = segs[i][0][-1]
	for j in segs.size():
		if j == i or seen.has(j) or (segs[j][0][0] as Vector2).distance_to(e) > 30.0: continue
		var c := _chain(segs, j, seen + [i]); var l := 0.0
		for k in c: l += _len(segs[k][0])
		if l > bl: bl = l; out = [i] + c
	return out

func _gate(p: PackedVector2Array, k: int) -> Array:
	var d := (p[mini(k + 2, p.size() - 1)] - p[maxi(k - 2, 0)]).normalized(); var w := Vector2(-d.y, d.x); var c := p[k]; var l := 3.0; var r := 3.0
	while l < 26.0 and mask.piste(c.x - w.x * (l + 1.0), c.y - w.y * (l + 1.0)) > 0.45: l += 1.0
	while r < 26.0 and mask.piste(c.x + w.x * (r + 1.0), c.y + w.y * (r + 1.0)) > 0.45: r += 1.0
	return [c + w * (r - l) * 0.5, d, (l + r) * 0.5]

## téléportation : on repart de zéro
func reset() -> void:
	live.clear(); _prev = Vector2.INF; _hold = 0.0; shown = {}

func _cross(g: Array, p: Vector2) -> float:                                    # fraction du pas où la ligne est franchie, ou -1
	var a: float = (_prev - g[0]).dot(g[1]); var b: float = (p - g[0]).dot(g[1])
	if a >= 0.0 or b < 0.0 or b - a > 40.0: return -1.0
	var u: float = a / (a - b); var x := (_prev.lerp(p, u) - g[0] as Vector2).dot(Vector2(-g[1].y, g[1].x))
	return u if absf(x) < float(g[2]) + 5.0 else -1.0

func step(dt: float, sk: Skier, run: Dictionary) -> void:
	var p := Vector2(sk.pos.x, sk.pos.z); _hold = maxf(0.0, _hold - dt)
	if _prev == Vector2.INF: _prev = p; return
	for r in live.duplicate():
		var l: Dictionary = r.line; var u := _cross(l.b, p) if r.k > l.s1 - 12 else -1.0
		r.vmax = maxf(r.vmax, sk.speed() * 3.6)
		if u >= 0.0: r.time += dt * u; live.erase(r); _done(r, run); continue
		r.time += dt
		var bd := INF; var bk: int = r.k
		for k in range(maxi(0, r.k - 6), mini(l.p.size(), r.k + 14)):
			var d: float = l.p[k].distance_to(p)
			if d < bd: bd = d; bk = k
		r.k = bk; r.away = r.away + dt if bd > LEAVE or sk.pos.y > r.top + 8.0 else 0.0
		var f: float = float(r.k - l.s0) / (l.s1 - l.s0)
		if r.splits.size() < 3 and f >= 0.25 * (r.splits.size() + 1):
			r.splits.append(r.time); var b: Dictionary = best.get(l.name, {}); var i: int = r.splits.size() - 1
			if b.has("splits") and i < b.splits.size(): r.gap = r.time - float(b.splits[i]); r.gap_t = 3.0
		r.gap_t = maxf(0.0, r.gap_t - dt)
		if r.away > 2.5 or (r.k >= l.p.size() - 1 and bd > 25.0):
			live.erase(r)
			if live.is_empty() and r.time > 6.0: shown = {"title": l.name, "time": -1.0, "info": "Chrono arrêté : tu as quitté la piste", "k": -1.0, "diff": l.diff, "hot": 0}; _hold = 3.0
	for l in lines:
		if absf(l.a[0].x - p.x) > 40.0 or absf(l.a[0].y - p.y) > 40.0 or _cross(l.a, p) < 0.0: continue
		live = live.filter(func(r): return r.line != l)
		live.append({"line": l, "time": dt * (1.0 - _cross(l.a, p)), "k": l.s0, "away": 0.0, "top": sk.pos.y, "vmax": 0.0, "splits": [], "gap": 0.0, "gap_t": 0.0, "jumps": run.get("jumps", 0), "style": int(run.get("style", 0))})
		_hold = 0.0; sounds.append("go")
	_prev = p
	if _hold > 0.0: return
	if live.is_empty(): shown = {}; return
	var r: Dictionary = live[-1]; var b: Dictionary = best.get(r.line.name, {})
	shown = {"title": r.line.name, "time": r.time, "k": clampf(float(r.k - r.line.s0) / (r.line.s1 - r.line.s0), 0.0, 1.0), "diff": r.line.diff, "hot": 0,
		"info": ("%+.1f s sur ton record" % r.gap).replace(".", ",") if r.gap_t > 0.0 else ("Record  " + GameMenu.fmt(b.time) if b.has("time") else "Du départ à l'arrivée de la piste")}
	if r.gap_t > 0.0: shown.hot = -1 if r.gap > 0.0 else 1

func _done(r: Dictionary, run: Dictionary) -> void:
	var nm: String = r.line.name; var b: Dictionary = best.get(nm, {}); var old := float(b.get("time", 0.0)); var rec: bool = old <= 0.0 or r.time < old
	var t := "Premier temps enregistré" if old <= 0.0 else (("Nouveau record !   %.1f s de mieux" % (old - r.time)) if rec else ("À %.1f s de ton record" % (r.time - old))).replace(".", ",")
	t += "\nmax %d km/h" % roundi(r.vmax)
	var n: int = int(run.get("jumps", 0)) - int(r.jumps); var st: int = int(run.get("style", 0)) - int(r.style)
	if n > 0: t += "   %d saut%s" % [n, "s" if n > 1 else ""]
	if st > 0: t += "   figures %d" % st
	shown = {"title": nm + "  ·  arrivée", "time": r.time, "info": t, "k": 1.0, "diff": r.line.diff, "hot": 1 if rec else 0}; _hold = 8.0; sounds.append("medal" if rec else "gate")
	if rec:
		best[nm] = {"time": r.time, "splits": r.splits}
		if save:
			var f := FileAccess.open(SAVE, FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(best))
