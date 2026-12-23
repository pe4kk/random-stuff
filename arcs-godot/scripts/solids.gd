## Tout ce qui est dur : parois, dessus des rochers, toits, murs, piliers, cabanes, arches.
## Deux questions : « sur quoi repose-t-on ici ? » (ground) et « dans quoi est-on entré ? » (wall).
class_name Solids
extends RefCounted

const C := 4.0
var hf: HeightField
var rocks: Rocks
var station: Station
var boxes := {}                  # case de 8 m -> [ {c, ax, hx, hz, y0, y1, soft, msg} ]
var _tri := PackedVector3Array()  # parois, triplets de sommets (monde)
var _tg := {}                    # case de 4 m -> triangles de paroi
var _near := {}                  # cases de 8 m où le sol peut être autre chose que la neige (élargies d'une case)

func _init(h: HeightField) -> void: hf = h

static func _k(x: float, z: float) -> Vector2i: return Vector2i(floori(x / 8.0), floori(z / 8.0))
func near(x: float, z: float) -> bool: return _near.has(Vector2i(floori(x / 8.0), floori(z / 8.0)))

func _mark(x0: float, z0: float, x1: float, z1: float) -> void:
	for i in range(floori(x0 / 8.0) - 1, floori(x1 / 8.0) + 2):
		for j in range(floori(z0 / 8.0) - 1, floori(z1 / 8.0) + 2): _near[Vector2i(i, j)] = true

func add_cliff(v: PackedVector3Array, o: Vector3) -> void:
	var base := _tri.size() / 3
	for q in v: _tri.append(q + o)
	for t in v.size() / 3:
		var a := _tri[(base + t) * 3]; var b := _tri[(base + t) * 3 + 1]; var c := _tri[(base + t) * 3 + 2]
		for i in range(floori(minf(a.x, minf(b.x, c.x)) / C), floori(maxf(a.x, maxf(b.x, c.x)) / C) + 1):
			for j in range(floori(minf(a.z, minf(b.z, c.z)) / C), floori(maxf(a.z, maxf(b.z, c.z)) / C) + 1):
				var k := Vector2i(i, j)
				if not _tg.has(k): _tg[k] = PackedInt32Array(); _mark(i * C, j * C, i * C + C, j * C + C)
				_tg[k].append(base + t)

## toutes les parois d'un coup, sur un autre cœur pendant que le reste se charge ; finish() l'attend
var _job := -1
func add_cliffs(list: Array) -> void:
	_job = WorkerThreadPool.add_task(func():
		for e in list: add_cliff(e[0], e[1]), true)

func finish() -> void:
	if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job); _job = -1
	rocks.finish()
	for k in rocks._near: _mark(k.x * 8.0 + 1.0, k.y * 8.0 + 1.0, k.x * 8.0 + 7.0, k.y * 8.0 + 7.0)
	for k in station._polys: _mark(k.x * 24.0, k.y * 24.0, k.x * 24.0 + 23.9, k.y * 24.0 + 23.9)
	for k in boxes: _mark(k.x * 8.0 + 1.0, k.y * 8.0 + 1.0, k.x * 8.0 + 7.0, k.y * 8.0 + 7.0)

## boîte orientée : t = repère monde de l'objet, c = centre local (x, z), h = demi-tailles, y0..y1 = hauteurs locales
func box(t: Transform3D, c: Vector2, h: Vector2, y0: float, y1: float, msg: String, soft := false, node: Node3D = null) -> void:
	var w := t * Vector3(c.x, 0, c.y); var r := h.length()
	var b := {"c": Vector2(w.x, w.z), "ax": Vector2(t.basis.x.x, t.basis.x.z).normalized(), "h": h, "y0": t.origin.y + y0, "y1": t.origin.y + y1, "soft": soft, "msg": msg, "node": node}
	for i in range(floori((w.x - r - 1.0) / 8.0), floori((w.x + r + 1.0) / 8.0) + 1):
		for j in range(floori((w.z - r - 1.0) / 8.0), floori((w.z + r + 1.0) / 8.0) + 1):
			var k := Vector2i(i, j)
			if not boxes.has(k): boxes[k] = []
			boxes[k].append(b)

## hauteur de la paroi rocheuse à la verticale d'un point (-INF s'il n'y en a pas)
func cliff(x: float, z: float) -> float:
	var out := -INF
	for t in _tg.get(Vector2i(floori(x / C), floori(z / C)), PackedInt32Array()):
		var a := _tri[t * 3]; var b := _tri[t * 3 + 1]; var c := _tri[t * 3 + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-6: continue
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d; var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		if u < -0.001 or v < -0.001 or u + v > 1.001: continue
		out = maxf(out, u * a.y + v * b.y + (1.0 - u - v) * c.y)
	return out

## surface dure la plus haute sous y : [hauteur, matière] ; matière 0 rien, 1 roche, 2 toit enneigé, 3 dessus d'objet
func ground(x: float, z: float, y: float, with_rocks := true) -> Array:
	var h := -INF; var m := 0
	var c := cliff(x, z)
	if c < y + 1.0 and c > h: h = c; m = 1
	if with_rocks:
		c = rocks.top(x, z, y)
		if c > h: h = c; m = 1
	c = station.roof(Vector2(x, z), y)
	if c > h: h = c; m = 2
	for b in boxes.get(_k(x, z), []):
		var o := Vector2(x, z) - (b.c as Vector2)
		if b.node == null and b.y1 < y and b.y1 > h and absf(o.dot(b.ax)) < b.h.x and absf(o.cross(b.ax)) < b.h.y: h = b.y1; m = 3
	return [h, m]

## boule de rayon r à la hauteur y0..y1 : [point corrigé, normale sortante, message, mou] ou []
func wall(p: Vector2, r: float, y0: float, y1: float) -> Array:
	for b in boxes.get(_k(p.x, p.y), []):
		if y0 > b.y1 or y1 < b.y0 or (b.node != null and not b.node.is_visible_in_tree()): continue
		var ax: Vector2 = b.ax; var az := Vector2(-ax.y, ax.x); var o: Vector2 = p - b.c; var l := Vector2(o.dot(ax), o.dot(az)); var h: Vector2 = b.h
		var q := l.clamp(-h, h); var e := l - q; var n: Vector2; var d := e.length()
		if d >= r: continue
		if d > 0.0001: n = e / d
		else:
			var gx := h.x - absf(l.x); var gz := h.y - absf(l.y)
			if gx < gz: n = Vector2(signf(l.x) if l.x != 0.0 else 1.0, 0); q.x = h.x * n.x
			else: n = Vector2(0, signf(l.y) if l.y != 0.0 else 1.0); q.y = h.y * n.y
		var w := q + n * r
		return [b.c + ax * w.x + az * w.y, ax * n.x + az * n.y, b.msg, b.soft]
	return station.hit(p, r, y0)
