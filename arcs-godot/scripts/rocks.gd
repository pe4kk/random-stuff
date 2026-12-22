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
var _shape := []                    # par modèle : [bas, haut, rayons sur AZ directions x LV hauteurs]
const AZ := 32
const LV := 9

func _init(path: String, hf: HeightField, mat: Material, meshes: Array, talus: Mesh) -> void:
	var raw := FileAccess.get_file_as_bytes(path).to_float32_array()
	var n := raw.size() / 6
	_raw = raw; _hf = hf
	for k in 4: _shape.append(_silhouette(meshes[k]))
	xs.resize(n); zs.resize(n); hs.resize(n); rs.resize(n)
	var buckets := {}
	for i in n:
		var x := raw[i * 6]; var z := raw[i * 6 + 1]; var r := raw[i * 6 + 2]
		xs[i] = x; zs[i] = z; hs[i] = r * 0.8; rs[i] = r * 0.62
		var g := Vector2i(floori(x / GCELL), floori(z / GCELL))
		if not _grid.has(g): _grid[g] = PackedInt32Array()
		_grid[g].append(i)
		if r > 0.3:
			for ci in range(floori((x - r * 1.6) / 8.0), floori((x + r * 1.6) / 8.0) + 1):
				for cj in range(floori((z - r * 1.6) / 8.0), floori((z + r * 1.6) / 8.0) + 1):
					var c8 := Vector2i(ci, cj)
					if not _near.has(c8): _near[c8] = PackedInt32Array()
					_near[c8].append(i)
		# petits et gros blocs séparés : les petits disparaissent bien avant ; clé z : modèle, +10 = petits, 20 = talus de neige
		var small := 10 if r < 1.6 else 0
		var ks := [Vector3i(floori(x / 512.0), floori(z / 512.0), int(raw[i * 6 + 5]) + small)]
		if r > 1.2 and hf.normal(x, z, 3.0).y > 0.89: ks.append(Vector3i(ks[0].x, ks[0].y, 20))
		for k in ks:
			if not buckets.has(k): buckets[k] = PackedInt32Array()
			buckets[k].append(i)
	for k in buckets:
		var ids: PackedInt32Array = buckets[k]
		var c := Vector3((k.x + 0.5) * 512.0, 0, (k.y + 0.5) * 512.0)
		c.y = hf.height(c.x, c.z)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		mm.mesh = talus if k.z == 20 else meshes[k.z % 10 + (4 if k.z >= 10 else 0)]; mm.instance_count = ids.size()
		for q in ids.size():
			var i := ids[q]
			var r := raw[i * 6 + 2]
			var b := _basis(i, k.z == 20)
			mm.set_instance_transform(q, Transform3D(b.scaled_local(Vector3.ONE * r), Vector3(xs[i], hf.height(xs[i], zs[i]) - r * (0.02 if k.z == 20 else 0.12), zs[i]) - c))
			var v := 0.85 + fmod(i * 0.618, 1.0) * 0.35
			mm.set_instance_custom_data(q, Color(v, v * 0.985, v * 0.97))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm; mi.material_override = mat; mi.position = c
		mi.visibility_range_end = 2600.0 if k.z < 10 else (700.0 if k.z < 20 else 900.0)
		if k.z == 20: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if k.z < 10:                              # gradins de près ; au loin, le même bloc sans gradins ni ombre portée
			mi.visibility_range_end = 750.0
			var m2 := mm.duplicate() as MultiMesh; m2.mesh = meshes[k.z + 4]
			var loin := MultiMeshInstance3D.new(); loin.multimesh = m2; loin.material_override = mat; loin.position = c; loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			loin.visibility_range_begin = 750.0; loin.visibility_range_end = 2600.0; add_child(loin)

## le bloc penche à moitié avec la pente, comme une dalle qui affleure
func _basis(i: int, talus := false) -> Basis:
	var nrm := _hf.normal(xs[i], zs[i], 4.0)
	var up := nrm if talus else nrm.lerp(Vector3.UP, 0.55).normalized()
	var ax := up.cross(Vector3(sin(_raw[i * 6 + 3]), 0, cos(_raw[i * 6 + 3]))).normalized()
	return Basis(ax, up, ax.cross(up)) * Basis(Vector3.RIGHT, 0.0 if talus else _raw[i * 6 + 4])

## contour du modèle, tranche par tranche : c'est lui qu'on touche, pas un cylindre
func _silhouette(m: Mesh) -> Array:
	var v := m.get_faces(); var bb := m.get_aabb(); var y0 := bb.position.y; var y1 := bb.end.y
	var out := PackedFloat32Array(); out.resize(AZ * LV)
	for l in LV:
		var y := lerpf(y0, y1, (l + 0.02) / (LV - 0.96))
		for i in range(0, v.size(), 3):
			var c := PackedVector2Array()
			for e in 3:
				var a := v[i + e]; var b := v[i + (e + 1) % 3]
				if (a.y - y) * (b.y - y) < 0.0: var h := a.lerp(b, (y - a.y) / (b.y - a.y)); c.append(Vector2(h.x, h.z))
			if c.size() < 2: continue
			for k in AZ:
				var h = Geometry2D.segment_intersects_segment(Vector2.ZERO, Vector2(sin(TAU * k / AZ), cos(TAU * k / AZ)) * 4.0, c[0], c[1])
				if h != null: out[l * AZ + k] = maxf(out[l * AZ + k], h.length())
	return [y0, y1, out]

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
	if not _inv.has(i): var b := _basis(i); _inv[i] = [b.transposed(), b, Vector3(xs[i], _hf.height(xs[i], zs[i]) - r * 0.12, zs[i])]
	var o: Array = _inv[i]; var s: Array = _shape[int(_raw[i * 6 + 5])]
	var q: Vector3 = (o[0] as Basis) * (p - (o[2] as Vector3)) / r
	if q.y > s[1] or q.y < s[0]: return Vector3.ZERO
	var lv: float = (q.y - s[0]) / (s[1] - s[0]) * (LV - 1); var az := fposmod(atan2(q.x, q.z), TAU) / TAU * AZ
	var l0 := mini(int(lv), LV - 2); var k0 := int(az) % AZ; var k1 := (k0 + 1) % AZ; var fl := lv - l0; var fk := az - floorf(az); var t: PackedFloat32Array = s[2]
	var ra := lerpf(t[l0 * AZ + k0], t[(l0 + 1) * AZ + k0], fl); var rb := lerpf(t[l0 * AZ + k1], t[(l0 + 1) * AZ + k1], fl); var rr := lerpf(ra, rb, fk)
	var d := (rr - Vector2(q.x, q.z).length()) * r + rad
	if rr < 0.02 or d <= 0.0: return Vector3.ZERO
	var u := Vector3(sin(TAU * az / AZ), 0, cos(TAU * az / AZ)); var slope := clampf((rb - ra) / (TAU / AZ) / rr, -2.0, 2.0)
	var nl := (u - Vector3(u.z, 0, -u.x) * slope).normalized(); var nw: Vector3 = (o[1] as Basis) * nl; nw.y = 0.0
	return nw.normalized() * d * nl.dot(u)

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
