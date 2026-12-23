## Rochers à facettes posés sur les vraies barres rocheuses (tools/place_rocks.py), avec collision.
class_name Rocks
extends Node3D

const GCELL := 16.0
var xs := PackedFloat32Array()
var zs := PackedFloat32Array()
var hs := PackedFloat32Array()      # hauteur au-dessus de la neige
var rs := PackedFloat32Array()      # rayon de collision
var _grid := {}
var _raw: PackedFloat32Array
var _hf: HeightField
var _near := {}                     # carrés de 8 m -> rochers qui les touchent
var _inv := {}                      # rocher -> [repère inverse, repère, centre], calculé à la première approche
var _vol: PackedFloat32Array

var _job := -1

func _init(path: String, hf: HeightField, mat: Material, meshes: Array, talus: Mesh) -> void:
	var raw := FileAccess.get_file_as_bytes(path).to_float32_array()
	var n := raw.size() / 6
	_raw = raw; _hf = hf
	_vol = FileAccess.get_file_as_bytes("res://data/rocks_sdf.f32").to_float32_array()
	xs.resize(n); zs.resize(n); hs.resize(n); rs.resize(n)
	for i in n: var r := raw[i * 6 + 2]; xs[i] = raw[i * 6]; zs[i] = raw[i * 6 + 1]; hs[i] = r * 0.8; rs[i] = r * 0.62
	_job = WorkerThreadPool.add_task(_index, true)
	# par carrés de 512 m, chacun sur le premier cœur libre : [clé, numéros, transformations]
	var cells := {}
	for i in n:
		var k := Vector2i(floori(xs[i] / 512.0), floori(zs[i] / 512.0))
		if not cells.has(k): cells[k] = PackedInt32Array()
		cells[k].append(i)
	var keys := cells.keys(); var out := []; out.resize(keys.size())
	var g := WorkerThreadPool.add_group_task(func(q: int): out[q] = _cell(keys[q], cells[keys[q]]), keys.size(), -1, true); WorkerThreadPool.wait_for_group_task_completion(g)
	for cell in out:
		for e in cell:
			var kz: int = e[0]; var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
			mm.mesh = talus if kz == 20 else meshes[kz % 10 + (4 if kz >= 10 else 0)]; mm.instance_count = e[2].size() / 16; mm.buffer = e[2]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm; mi.material_override = mat; mi.position = e[1]
			mi.visibility_range_end = 2600.0 if kz < 10 else (700.0 if kz < 20 else 900.0)
			if kz == 20: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			if kz < 10:                              # gradins de près ; au loin, le même bloc sans gradins ni ombre portée
				mi.visibility_range_end = 750.0
				var m2 := MultiMesh.new(); m2.transform_format = mm.transform_format; m2.use_custom_data = true; m2.mesh = meshes[kz + 4]; m2.instance_count = mm.instance_count; m2.buffer = e[2]
				var loin := MultiMeshInstance3D.new(); loin.multimesh = m2; loin.material_override = mat; loin.position = e[1]; loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				loin.visibility_range_begin = 750.0; loin.visibility_range_end = 2600.0; add_child(loin)

## cases de recherche (collisions)
func _index() -> void:
	for i in xs.size():
		var x := xs[i]; var z := zs[i]; var r := _raw[i * 6 + 2]; var g := Vector2i(floori(x / GCELL), floori(z / GCELL))
		if not _grid.has(g): _grid[g] = PackedInt32Array()
		_grid[g].append(i)
		if r > 0.3:
			for ci in range(floori((x - r * 1.6) / 8.0), floori((x + r * 1.6) / 8.0) + 1):
				for cj in range(floori((z - r * 1.6) / 8.0), floori((z + r * 1.6) / 8.0) + 1):
					var c8 := Vector2i(ci, cj)
					if not _near.has(c8): _near[c8] = PackedInt32Array()
					_near[c8].append(i)
func finish() -> void:
	if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job); _job = -1

## un carré : petits et gros blocs séparés (les petits disparaissent bien avant) ; numéro de modèle, +10 = petits, 20 = talus de neige
func _cell(cell: Vector2i, all: PackedInt32Array) -> Array:
	var sets := {}; var out := []; var c := Vector3((cell.x + 0.5) * 512.0, 0, (cell.y + 0.5) * 512.0); c.y = _hf.height(c.x, c.z)
	for i in all:
		var r := _raw[i * 6 + 2]; var k := int(_raw[i * 6 + 5]) + (10 if r < 1.6 else 0)
		if not sets.has(k): sets[k] = PackedInt32Array()
		sets[k].append(i)
		if r > 1.2 and _hf.normal(xs[i], zs[i], 3.0).y > 0.89:
			if not sets.has(20): sets[20] = PackedInt32Array()
			sets[20].append(i)
	for k: int in sets:
		var ids: PackedInt32Array = sets[k]; var b := PackedFloat32Array(); b.resize(ids.size() * 16); var o := 0
		for i in ids:
			var r := _raw[i * 6 + 2]; var q := _basis(i, k == 20).scaled_local(Vector3.ONE * r); var v := 0.85 + fmod(i * 0.618, 1.0) * 0.35
			b[o] = q.x.x; b[o + 1] = q.y.x; b[o + 2] = q.z.x; b[o + 3] = xs[i] - c.x; b[o + 4] = q.x.y; b[o + 5] = q.y.y; b[o + 6] = q.z.y; b[o + 7] = _hf.height(xs[i], zs[i]) - (r * 0.02 if k == 20 else _sink(i)) - c.y
			b[o + 8] = q.x.z; b[o + 9] = q.y.z; b[o + 10] = q.z.z; b[o + 11] = zs[i] - c.z; b[o + 12] = v; b[o + 13] = v * 0.985; b[o + 14] = v * 0.97; b[o + 15] = 1.0; o += 16
		out.append([k, c, b])
	return out

## enfoncement : sur une pente raide, le bloc sort de la neige au lieu d'y être posé comme une barque
func _sink(i: int) -> float: return _raw[i * 6 + 2] * (0.12 + 0.42 * smoothstep(0.90, 0.62, _hf.normal(xs[i], zs[i], 4.0).y))

## le bloc penche à moitié avec la pente, comme une dalle qui affleure
func _basis(i: int, talus := false) -> Basis:
	var nrm := _hf.normal(xs[i], zs[i], 4.0)
	var up := nrm if talus else nrm.lerp(Vector3.UP, 0.55).normalized()
	var ax := up.cross(Vector3(sin(_raw[i * 6 + 3]), 0, cos(_raw[i * 6 + 3]))).normalized()
	return Basis(ax, up, ax.cross(up)) * Basis(Vector3.RIGHT, 0.0 if talus else _raw[i * 6 + 4])

## distance signée à la surface du modèle k (négative dedans), lue dans un volume calculé d'avance (tools/make_sdf.py)
const STEP := 0.08
const LO := Vector3(-1.76, -1.04, -1.76)
const NX := 45
const NY := 38
func _sdf(k: int, q: Vector3) -> float:
	var g := (q - LO) / STEP
	if g.x < 0.0 or g.y < 0.0 or g.z < 0.0 or g.x >= NX - 1 or g.y >= NY - 1 or g.z >= NX - 1: return 0.5
	var i := int(g.x); var j := int(g.y); var l := int(g.z); var u := g.x - i; var v := g.y - j; var w := g.z - l
	var o := ((k * NX + i) * NY + j) * NX + l; var X := NY * NX
	var a := lerpf(lerpf(_vol[o], _vol[o + 1], w), lerpf(_vol[o + NX], _vol[o + NX + 1], w), v)
	return lerpf(a, lerpf(lerpf(_vol[o + X], _vol[o + X + 1], w), lerpf(_vol[o + X + NX], _vol[o + X + NX + 1], w), v), u)

func _frame(i: int) -> Array:
	if not _inv.has(i): var b := _basis(i); _inv[i] = [b.transposed(), b, Vector3(xs[i], _hf.height(xs[i], zs[i]) - _sink(i), zs[i])]
	return _inv[i]

## dessus de rocher à la verticale de (x, z), sous la hauteur y (-INF s'il n'y en a pas)
func top(x: float, z: float, y: float) -> float:
	var out := -INF
	for i in _near.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), PackedInt32Array()):
		var r := _raw[i * 6 + 2]
		if Vector2(xs[i] - x, zs[i] - z).length_squared() > r * r * 2.56: continue
		var o := _frame(i); var k := int(_raw[i * 6 + 5]); var c: Vector3 = o[2]
		var h := minf(y, c.y + r * 1.6)
		for n in 24:
			var d := _sdf(k, (o[0] as Basis) * (Vector3(x, h, z) - c) / r) * r
			if d < 0.015:
				if n > 0 and h > out: out = h
				break
			h -= maxf(d, 0.02)
			if h < c.y - r or h < out: break
	return out

## de combien, et vers où, repousser une boule de rayon rad placée en p pour qu'elle ne touche plus aucun rocher
func probe(p: Vector3, rad: float) -> Vector3:
	var best := Vector3.ZERO
	for i in _near.get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), PackedInt32Array()):
		var e := probe_one(i, p, rad)
		if e.length_squared() > best.length_squared(): best = e
	return best

func probe_one(i: int, p: Vector3, rad: float) -> Vector3:
	var r := _raw[i * 6 + 2]
	if Vector2(xs[i] - p.x, zs[i] - p.z).length_squared() > (r * 1.6 + rad) * (r * 1.6 + rad): return Vector3.ZERO
	var o := _frame(i); var k := int(_raw[i * 6 + 5]); var q: Vector3 = (o[0] as Basis) * (p - (o[2] as Vector3)) / r
	var d := _sdf(k, q) * r
	if d >= rad: return Vector3.ZERO
	var e := 0.06
	var g := Vector3(_sdf(k, q + Vector3(e, 0, 0)) - _sdf(k, q - Vector3(e, 0, 0)), _sdf(k, q + Vector3(0, e, 0)) - _sdf(k, q - Vector3(0, e, 0)), _sdf(k, q + Vector3(0, 0, e)) - _sdf(k, q - Vector3(0, 0, e)))
	if g.length_squared() < 1e-9: g = q
	return (o[1] as Basis) * g.normalized() * (rad - d)

func nearest(x: float, z: float, r: float) -> Dictionary:
	var best := -1
	var bd := r
	var brad := 0.0
	var bs := INF
	for i in range(floori((x - r - 8.0) / GCELL), floori((x + r + 8.0) / GCELL) + 1):
		for j in range(floori((z - r - 8.0) / GCELL), floori((z + r + 8.0) / GCELL) + 1):
			for id in _grid.get(Vector2i(i, j), PackedInt32Array()):
				var d := Vector2(xs[id] - x, zs[id] - z).length()
				if d - rs[id] < bs: bs = d - rs[id]; best = id; bd = d; brad = rs[id]
	return {"i": best, "d": bd, "rad": brad}

## distance au rocher le plus proche (négative : dedans) ; pour les essais
func _deep(p: Vector3) -> float:
	var out := 1.0
	for i in _near.get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), PackedInt32Array()):
		var o := _frame(i); var r := _raw[i * 6 + 2]
		out = minf(out, _sdf(int(_raw[i * 6 + 5]), (o[0] as Basis) * (p - (o[2] as Vector3)) / r) * r)
	return out
