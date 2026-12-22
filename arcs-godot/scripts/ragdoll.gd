## Corps du skieur pendant une chute : 17 points reliés par des os rigides et des articulations limitées.
## Chaque point pèse, glisse, frotte et bute sur la vraie neige : rien ne la traverse, et l'élan du choc est conservé.
## Paires d'indices : pair = côté droit (-X), impair = côté gauche (+X), comme dans SkierBody.
class_name Ragdoll
extends RefCounted

enum { HIP, HIP_L, SHO, SHO_L, HEAD, ELB, ELB_L, WRI, WRI_L, KNE, KNE_L, ANK, ANK_L, TIP, TIP_L, TAIL, TAIL_L, COUNT }
# debout, un peu fléchi : +X gauche, +Y haut, +Z avant
const STAND: Array[Vector3] = [
	Vector3(-0.115, 0.95, -0.12), Vector3(0.115, 0.95, -0.12), Vector3(-0.206, 1.42, 0.04), Vector3(0.206, 1.42, 0.04), Vector3(0, 1.68, 0.12),
	Vector3(-0.38, 1.23, 0.02), Vector3(0.38, 1.23, 0.02), Vector3(-0.46, 1.12, 0.26), Vector3(0.46, 1.12, 0.26),
	Vector3(-0.15, 0.60, 0.20), Vector3(0.15, 0.60, 0.20), Vector3(-0.13, 0.173, -0.045), Vector3(0.13, 0.173, -0.045),
	Vector3(-0.13, 0.02, 0.88), Vector3(0.13, 0.02, 0.88), Vector3(-0.13, 0.02, -0.76), Vector3(0.13, 0.02, -0.76)]
const RAD: Array[float] = [0.15, 0.15, 0.13, 0.13, 0.15, 0.06, 0.06, 0.06, 0.06, 0.08, 0.08, 0.10, 0.10, 0.02, 0.02, 0.02, 0.02]
const INV: Array[float] = [0.35, 0.35, 0.4, 0.4, 0.9, 1.6, 1.6, 2.0, 2.0, 0.9, 0.9, 1.2, 1.2, 2.5, 2.5, 2.5, 2.5]      # 1 / masse
const BRAKE := 5.2
const BOOT := [0.20, -0.12]                # bout et talon de la chaussure, une fois le ski déchaussé

var p: Array[Vector3] = []
var q: Array[Vector3] = []                 # positions au pas précédent
var prev: Array[Vector3] = []              # pour l'affichage entre deux pas
var com := Vector3.ZERO
var vel := Vector3.ZERO
var t := 0.0
var calm := 0.0
var thud := 0.0                            # plus gros choc au sol depuis la dernière lecture
var released := false
var free := []                             # skis déchaussés : [position, vitesse, cap, rotation du cap, penché]
var hf: HeightField
var _rest := 0                             # points posés sur un rocher
var _so: Solids = null                     # surfaces dures autour, s'il y en a
var _links := []                           # [a, b, min, max]

func _link(a: int, b: int, lo := 1.0, hi := 1.0) -> void:
	var d := STAND[a].distance_to(STAND[b]); _links.append([a, b, d * lo, d * hi])

func _init(h: HeightField, pos: Vector3, basis: Basis, v: Vector3) -> void:
	hf = h
	for i in COUNT:
		p.append(pos + basis * STAND[i]); prev.append(p[i]); q.append(p[i] - v / 120.0)
	for e in [[HIP, HIP_L], [SHO, SHO_L], [HIP, SHO], [HIP_L, SHO_L], [HIP, SHO_L], [HIP_L, SHO], [HEAD, SHO], [HEAD, SHO_L]]: _link(e[0], e[1])
	_link(HEAD, HIP, 0.90, 1.04); _link(HEAD, HIP_L, 0.90, 1.04)
	for s in 2:
		_link(HIP + s, KNE + s); _link(KNE + s, ANK + s); _link(SHO + s, ELB + s); _link(ELB + s, WRI + s)
		_link(ANK + s, TIP + s); _link(ANK + s, TAIL + s); _link(TIP + s, TAIL + s)
		_links.append([HIP + s, ANK + s, 0.42, 0.915]); _links.append([SHO + s, WRI + s, 0.22, 0.53])
		_links.append([KNE + s, SHO + s, 0.36, 1.05]); _links.append([WRI + s, HIP + s, 0.24, 2.0]); _links.append([ELB + s, HEAD, 0.24, 2.0]); _links.append([WRI + s, HEAD, 0.24, 2.0])
		_links.append([KNE + s, HIP + 1 - s, 0.40, 2.0])
		_link(KNE + s, TIP + s, 0.90, 1.10); _link(KNE + s, TAIL + s, 0.92, 1.12)           # la chaussure bloque la cheville
	_links.append([KNE, KNE_L, 0.20, 0.75]); _links.append([ANK, ANK_L, 0.22, 0.95]); _links.append([TIP, TIP_L, 0.20, 1.7]); _links.append([TAIL, TAIL_L, 0.20, 1.7]); _links.append([WRI, WRI_L, 0.22, 2.0])
	com = pos + basis * Vector3(0, 0.95, 0); vel = v

## élan ajouté au haut du corps (choc à hauteur d'épaules) ou aux pieds (skis arrêtés net)
func push(high: Vector3, low := Vector3.ZERO) -> void:
	for i in COUNT:
		var k := clampf((p[i] - com).y + 0.5, 0.0, 1.0)
		q[i] -= (high * k + low * (1.0 - k)) / 120.0

## gros choc : les fixations lâchent, les skis filent de leur côté
func release() -> void:
	if released: return
	released = true
	for s in 2:
		var f := (p[TIP + s] - p[TAIL + s]).normalized(); var a := p[ANK + s]; var v := (a - q[ANK + s]) * 120.0
		free.append([a - Vector3(0, 0.15, 0), v * 0.9 + Vector3(0.6 * (s * 2 - 1), 0.8, 0.0), atan2(f.x, f.z), (s * 2 - 1) * minf(3.0, v.length() * 0.18), 0.5 * (s * 2 - 1)])
		var dn := (p[TIP + s] + p[TAIL + s]) * 0.5
		var low := dn + f * (a - dn).dot(f)
		for e in [[TIP + s, BOOT[0]], [TAIL + s, BOOT[1]]]: p[e[0]] = low + f * e[1]; q[e[0]] = p[e[0]] - v / 120.0
	for l in _links:
		if l[1] >= TIP or l[0] >= TIP:
			var d := p[l[0]].distance_to(p[l[1]])
			if l[0] >= TIP and l[1] - l[0] == 1: l[2] = 0.12; l[3] = 1.2
			elif l[0] == KNE or l[0] == KNE_L: l[2] = d * 0.88; l[3] = d * 1.12
			else: l[2] = d; l[3] = d

func step(dt: float, world: Skier = null) -> void:
	t += dt; _rest = 0
	_so = world.solids if world != null and world.solids != null and world.solids.near(com.x, com.z) else null
	for i in COUNT: prev[i] = p[i]
	var n := hf.normal(com.x, com.z, 1.2)
	var down := 0; var mean := Vector3.ZERO; var wt := 0.0
	for i in COUNT: var m := 1.0 / INV[i]; mean += (p[i] - q[i]) * m; wt += m
	mean /= wt
	var calmer := 1.0 - exp(-dt * 2.2)                 # muscles : le corps résiste, il ne tournoie pas comme une toupie
	for i in COUNT:
		var d := (p[i] - q[i]).lerp(mean, calmer)
		var rel := d - mean; var l := rel.length()
		if l > 9.0 * dt: d = mean + rel * (9.0 * dt / l)
		q[i] = p[i]; p[i] += d + Vector3(0, -9.81 * dt * dt, 0)
	for it in 7:
		for l in _links:
			var a: int = l[0]; var b: int = l[1]; var e := p[b] - p[a]; var d := e.length()
			var c := clampf(d, l[2], l[3])
			if d < 0.0001 or c == d: continue
			e *= (d - c) / d / (INV[a] + INV[b]); p[a] += e * INV[a]; p[b] -= e * INV[b]
		if it % 3 == 0: _joints()
		if it >= 4: _ground(n, dt, it == 6)
	for i in COUNT:
		if (p[i].y - _floor(p[i])) * n.y < RAD[i] + 0.03: down += 1
	if world != null: _solids(world, dt); down += _rest
	# frottement de la neige : le corps laboure et ralentit, un peu plus quand il va vite
	for i in COUNT:
		if (p[i].y - _floor(p[i])) * n.y < RAD[i] + 0.02:
			var v := p[i] - q[i]; var vt := v - n * v.dot(n); var l := vt.length()
			if l > 0.00001:
				var hard := maxf(0.0, -mean.dot(n) - 0.012) * 0.6
				q[i] += vt * minf(1.0, ((5.0 + 0.4 * l / dt) * dt * dt + hard) / l)
	# le corps entier est freiné dès qu'il porte sur la neige (il s'y enfonce un peu), même si peu de points touchent
	var mt := mean - n * mean.dot(n); var ml := mt.length()
	if down > 1 and ml > 0.00001:
		var cut := mt * minf(1.0, minf(1.0, down / 5.0) * (BRAKE + 0.16 * ml / dt) * dt * dt / ml)
		for i in COUNT: q[i] += cut
	var c2 := Vector3.ZERO; var v2 := Vector3.ZERO
	for i in COUNT: var m := 1.0 / INV[i]; c2 += p[i] * m; v2 += (p[i] - q[i]) * m
	com = c2 / wt; vel = v2 / wt / dt
	calm = calm + dt if vel.length() < 1.3 and down > 2 else 0.0
	for f in free: _slide_ski(f, dt)

## genoux vers l'avant, coudes vers l'arrière
func _joints() -> void:
	var left := p[HIP_L] - p[HIP]; var up := p[SHO] + p[SHO_L] - p[HIP] - p[HIP_L]; var f := left.cross(up).normalized()
	for s in 2:
		var k := (p[KNE + s] - (p[HIP + s] + p[ANK + s]) * 0.5).dot(f)
		if k < 0.05: var c := f * (0.05 - k) * 0.5; p[KNE + s] += c; p[ANK + s] -= c * 0.7; p[HIP + s] -= c * 0.25
		var h := (p[KNE + s] - p[HIP + s]).dot(f)
		if h < -0.10: p[KNE + s] += f * (-0.10 - h) * 0.5
		var e := (p[ELB + s] - (p[SHO + s] + p[WRI + s]) * 0.5).dot(f)
		if e > -0.02: p[ELB + s] -= f * (e + 0.02) * 0.5; p[WRI + s] += f * (e + 0.02) * 0.4

## neige, paroi ou toit sous un point (les rochers sont traités en volume par _solids)
func _floor(v: Vector3) -> float:
	var g := hf.height(v.x, v.z)
	return g if _so == null else maxf(g, _so.ground(v.x, v.z, v.y + 0.45, false)[0])

func _ground(n: Vector3, dt: float, last: bool) -> void:
	for i in COUNT:
		var d := (p[i].y - _floor(p[i])) * n.y - RAD[i]
		if d < 0.0:
			if last: thud = maxf(thud, -(p[i] - q[i]).dot(n) / dt if i < ELB else 0.0)
			p[i] -= n * d

## obstacles (tronc, rocher, mur) : le corps bute dessus, il ne rebondit pas comme un ressort
func _solids(world: Skier, dt: float) -> void:
	var tr := world.forest.nearest(com.x, com.z, 4.0) if world.forest != null else {"i": -1}
	var wall: bool = _so != null and _so.wall(Vector2(com.x, com.z), 1.6, com.y - 1.2, com.y + 1.2).size() > 0 or world.station != null and world.station.hit(Vector2(com.x, com.z), 1.6, com.y).size() > 0
	var skirt := minf(3.6, world.forest.hs[tr.i] * 0.32) + 0.3 if tr.i >= 0 else 0.0
	for i in TIP:
		var e := world.rocks.probe(p[i], RAD[i]) if world.rocks != null else Vector3.ZERO
		if tr.i >= 0 and p[i].y < hf.height(p[i].x, p[i].z) + world.forest.hs[tr.i] * 0.9:
			var o := Vector3(p[i].x - world.forest.xs[tr.i], 0, p[i].z - world.forest.zs[tr.i]); var l := o.length(); var r: float = tr.rad * 0.7 + RAD[i]
			if l < r and l > 0.001: e += o * ((r - l) / l)
			elif l < skirt and l > 0.001 and p[i].y < hf.height(p[i].x, p[i].z) + 1.2: p[i] += o / l * 0.016; q[i] += o / l * 0.0155      # les branches repoussent doucement vers l'extérieur
		if wall:
			var h := world.solids.wall(Vector2(p[i].x, p[i].z), RAD[i], p[i].y - RAD[i], p[i].y + RAD[i])
			if h.size() > 0: e += Vector3(h[0].x - p[i].x, 0, h[0].y - p[i].z)
		if world.station != null: q[i] -= world.station.props.net_push(world, p[i], (p[i] - q[i]) / dt) * dt * dt
		var m := e.length()
		if m < 0.0001: continue
		if e.y > 0.4 * m: _rest += 1
		var u := e / m; e = u * minf(m, 0.12); var v := p[i] - q[i]; var vn := v.dot(u)
		p[i] += e; q[i] = p[i] - (v - u * minf(vn, 0.0) * 1.1) * 0.97
		if i < ELB: thud = maxf(thud, -vn * 120.0)

func _slide_ski(f: Array, dt: float) -> void:
	var v: Vector3 = f[1]; var x: Vector3 = f[0]; v.y -= 9.81 * dt; x += v * dt
	var g := hf.height(x.x, x.z)
	if x.y <= g:
		x.y = g; var n := hf.normal(x.x, x.z); v -= n * v.dot(n); var s := v.length(); v *= maxf(0.0, 1.0 - (4.5 + 0.5 * s) * dt / maxf(s, 0.01)); f[3] *= exp(-dt * 3.0); f[4] *= exp(-dt * 7.0)
	f[2] += f[3] * dt; f[0] = x; f[1] = v

## repère monde du ski s (0 droit, 1 gauche) : attaché à la chaussure
func ski(s: int, pts: Array[Vector3]) -> Transform3D:
	var f := (pts[TIP + s] - pts[TAIL + s]).normalized(); var u := pts[ANK + s] - pts[TAIL + s]; u = (u - f * u.dot(f)).normalized()
	var b := Basis(u.cross(f), u, f); return Transform3D(b, pts[ANK + s] - b * Vector3(0, 0.153, -0.045))

func free_ski(s: int) -> Transform3D:
	var x: Vector3 = free[s][0]; var n := hf.normal(x.x, x.z); var f := Vector3(sin(free[s][2]), 0, cos(free[s][2])); f = (f - n * f.dot(n)).normalized()
	return Transform3D(Basis(n.cross(f), n, f) * Basis(Vector3.BACK, free[s][4]), x + n * 0.015)

func points(u: float) -> Array[Vector3]:
	var o: Array[Vector3] = []
	for i in COUNT: o.append(prev[i].lerp(p[i], u))
	return o
