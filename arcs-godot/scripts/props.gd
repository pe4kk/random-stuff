## Ce qui cède : jalons, fanions, portes de slalom et jeunes sapins plient puis se redressent ;
## panneaux renversés ; filets qui retiennent. Chaque objet garde son dessin d'origine (un exemplaire de MultiMesh).
class_name Props
extends RefCounted

# hauteur, demi-largeur, part de vitesse perdue, bruit ; raideur 0 = reste couché
const KIND := {"JalonG": [2.1, 0.0, 0.015, "pole", 70.0], "JalonD": [2.1, 0.0, 0.015, "pole", 70.0], "Fanion": [2.4, 0.0, 0.015, "pole", 60.0],
	"Disque": [2.6, 0.0, 0.07, "sign", 0.0], "Poteau": [2.6, 0.0, 0.07, "sign", 0.0], "Fleche": [2.6, 0.0, 0.0, "", 0.0],
	"Porte": [2.35, 0.56, 0.03, "pole", 85.0], "Filet": [1.45, 3.0, 0.0, "net", 0.0], "Jeune": [2.0, 0.0, 0.035, "young", 34.0], "Bonhomme": [1.7, 0.18, 0.08, "young", 0.0]}
var grid := {}                   # case de 4 m -> objets
var live := []                   # objets en mouvement
var fallen := []                 # panneaux couchés, relevés quand on est loin
var hits: Array = []             # [bruit, force] de l'image, lus par main.gd
var station: Station

func add(name_: String, mm: MultiMesh, i: int, t: Transform3D, holder: Node3D) -> void:
	var k := "Jeune" if name_.begins_with("Jeune") else name_
	if not KIND.has(k): return
	var d: Array = KIND[k]; var o := t.origin; var ax := Vector2(t.basis.x.x, t.basis.x.z).normalized(); var reach: float = d[1] + (1.6 if k == "Filet" else 0.7)
	var e := {"k": k, "mm": mm, "i": i, "t": t, "o": o, "ax": ax, "h": t.basis.y.length() if k == "Jeune" else d[0], "w": d[1], "node": holder, "a": 0.0, "v": 0.0, "dir": Vector2.RIGHT, "on": false, "hit": false, "seen": -9.0, "side": 0.0, "labels": null}
	if k == "Fleche": e.o = Vector3(o.x - t.basis.z.normalized().x * 0.11, o.y - 2.35, o.z - t.basis.z.normalized().z * 0.11)
	for x in range(floori((o.x - reach) / 4.0), floori((o.x + reach) / 4.0) + 1):
		for z in range(floori((o.z - reach) / 4.0), floori((o.z + reach) / 4.0) + 1):
			var c := Vector2i(x, z)
			if not grid.has(c): grid[c] = []
			grid[c].append(e)

## tous les objets d'une sorte (captures d'essai)
func of(k: String) -> Array:
	var out := []
	for c in grid:
		for e in grid[c]:
			if e.k == k and (out.is_empty() or out[-1].i != e.i): out.append(e)
	return out

## contact du skieur (ou de son corps qui glisse) ; modifie sa vitesse
func touch(sk: Skier, dt: float) -> void:
	var p := Vector2(sk.pos.x, sk.pos.z); var down := sk.crash_t > 0.0
	for e in grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
		if not e.node.is_visible_in_tree(): continue
		var o := p - Vector2(e.o.x, e.o.z)
		if e.k == "Filet": _net(e, o, sk, dt, down); continue
		var s: float = clampf(o.dot(e.ax), -e.w, e.w)
		if (o - e.ax * s).length_squared() > 0.1225 or sk.pos.y > e.o.y + e.h: e.hit = false; continue
		if e.hit or e.a > 1.2: continue
		e.hit = true
		var v := Vector2(sk.vel.x, sk.vel.z); var sp := v.length()
		if sp < 0.4: continue
		var d: Array = KIND[e.k]
		e.dir = v / sp; e.v = clampf(sp * 1.3, 2.0, 16.0)
		if not e.on: e.on = true; live.append(e)
		if d[2] > 0.0 and not down: sk.vel *= 1.0 - d[2] * (clampf(e.h / 1.6, 0.3, 1.0) if e.k == "Jeune" else 1.0)
		if e.k in ["Disque", "Poteau"] and sp > 7.0 and not down: sk._stagger(0.4)
		if d[3] != "": hits.append([d[3], clampf(sp / 16.0, 0.25, 1.0)])

## le filet se tend, freine et rend très peu
func _net(e: Dictionary, o: Vector2, sk: Skier, dt: float, down: bool) -> void:
	var n := Vector2(-e.ax.y, e.ax.x); var d := o.dot(n)
	if absf(o.dot(e.ax)) > e.w + 0.15 or sk.pos.y > e.o.y + e.h: e.side = 0.0; return
	if e.side == 0.0 or sk.t - e.seen > 0.3: e.side = signf(d) if d != 0.0 else 1.0
	e.seen = sk.t
	var deep: float = 0.35 - d * e.side
	if deep <= 0.0: e.hit = false; return
	var m: Vector3 = Vector3(n.x, 0, n.y) * e.side; var c := -sk.vel.dot(m)
	if not e.hit:
		e.hit = true
		if c > 1.0: hits.append(["net", clampf(c / 12.0, 0.2, 1.0)])
		if not down:
			if c > 12.0 and sk.safe <= 0.0: sk._crash("Filet !", sk.vel * 0.75, Vector3.ZERO, -sk.vel * 0.15); return
			if c > 2.5: sk._stagger(c / 9.0)
	if not down: sk.vel += m * ((deep * 95.0 + maxf(c, 0.0) * 9.0) * dt); sk.vel -= sk.vel * minf(1.0, 0.8 * dt)
	e.dir = -n * e.side; e.a = maxf(e.a, minf(deep, 1.1)); e.v = 0.0
	if not e.on: e.on = true; live.append(e)

## poussée d'un filet sur un point du corps pendant une chute
func net_push(sk: Skier, p: Vector3, v: Vector3) -> Vector3:
	for e in grid.get(Vector2i(floori(p.x / 4.0), floori(p.z / 4.0)), []):
		if e.k != "Filet" or not e.node.is_visible_in_tree() or e.side == 0.0 or sk.t - e.seen > 1.5: continue
		var o := Vector2(p.x - e.o.x, p.z - e.o.z); var n := Vector2(-e.ax.y, e.ax.x); var deep: float = 0.2 - o.dot(n) * e.side
		if deep <= 0.0 or deep > 5.0 or absf(o.dot(e.ax)) > e.w + 0.1 or p.y > e.o.y + 1.6: continue
		var m: Vector3 = Vector3(n.x, 0, n.y) * e.side
		return m * (deep * (110.0 + 90.0 * deep) + maxf(0.0, -v.dot(m)) * (11.0 + 8.0 * deep))
	return Vector3.ZERO

func frame(dt: float, me: Vector3) -> void:
	for i in range(live.size() - 1, -1, -1):
		var e: Dictionary = live[i]; var k: float = KIND[e.k][4]
		if e.k == "Filet":
			if not e.hit or e.a <= 0.0: e.v += (-60.0 * e.a - 5.0 * e.v) * dt; e.a += e.v * dt
			if not e.hit and absf(e.a) < 0.01 and absf(e.v) < 0.1: e.a = 0.0; e.on = false
			e.hit = e.hit and e.seen > 0.0 and me.distance_to(e.o) < 6.0
		elif k > 0.0:                                     # tige souple : couchée par le passage, elle revient en oscillant
			e.v += (-k * e.a - 5.5 * e.v) * dt; e.a = clampf(e.a + e.v * dt, -0.5, 1.45)
			if e.a >= 1.45: e.v = minf(e.v, 0.0)
			if absf(e.a) < 0.004 and absf(e.v) < 0.05: e.a = 0.0; e.on = false
		else:                                             # panneau : il tombe et reste au sol
			e.v += 9.0 * sin(minf(e.a, 1.5)) * dt; e.a += e.v * dt
			if e.a > 1.5: e.a = 1.5; e.v *= -0.25; e.on = absf(e.v) > 0.3
			if not e.on: fallen.append(e)
		_draw(e)
		if not e.on: live.remove_at(i)
	for i in range(fallen.size() - 1, -1, -1):
		if me.distance_to(fallen[i].o) > 160.0: _reset(fallen[i]); fallen.remove_at(i)

func reset() -> void:
	for e in live + fallen: _reset(e)
	live.clear(); fallen.clear()

func _reset(e: Dictionary) -> void: e.a = 0.0; e.v = 0.0; e.on = false; e.hit = false; _draw(e)

func _draw(e: Dictionary) -> void:
	var t: Transform3D = e.t; var r := Transform3D()
	if e.k == "Filet": r = Transform3D(Basis(Vector3(e.dir.y, 0, -e.dir.x), e.a * 0.30), Vector3(e.dir.x, 0, e.dir.y) * e.a * 0.55)
	elif e.a != 0.0: r = Transform3D(Basis(Vector3(e.dir.y, 0, -e.dir.x).normalized(), e.a), Vector3.ZERO)
	var o := Transform3D(Basis(), e.o); r = o * r * o.affine_inverse()
	var g := r * t; g.origin -= e.node.position if e.node is MultiMeshInstance3D else Vector3.ZERO
	(e.mm as MultiMesh).set_instance_transform(e.i, g)
	if e.k in ["Disque", "Fleche"]:                       # le texte est peint sur le panneau : il tombe avec
		if e.labels == null:
			e.labels = []
			for l in station.labels:
				if Vector2(l.position.x - e.o.x, l.position.z - e.o.z).length() < 0.45: e.labels.append([l, l.transform])
		for l in e.labels: l[0].transform = r * (l[1] as Transform3D)
