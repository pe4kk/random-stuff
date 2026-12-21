## Rochers à facettes posés sur les vraies barres rocheuses (tools/place_rocks.py), avec collision.
class_name Rocks
extends Node3D

const GCELL := 16.0
var xs := PackedFloat32Array()
var zs := PackedFloat32Array()
var hs := PackedFloat32Array()      # hauteur au-dessus de la neige
var rs := PackedFloat32Array()      # rayon de collision
var _grid := {}

func _init(path: String, hf: HeightField, mat: Material, meshes: Array) -> void:
	var raw := FileAccess.get_file_as_bytes(path).to_float32_array()
	var n := raw.size() / 6
	xs.resize(n); zs.resize(n); hs.resize(n); rs.resize(n)
	var buckets := {}
	for i in n:
		var x := raw[i * 6]; var z := raw[i * 6 + 1]; var r := raw[i * 6 + 2]
		xs[i] = x; zs[i] = z; hs[i] = r * 0.8; rs[i] = r * 0.62
		var g := Vector2i(floori(x / GCELL), floori(z / GCELL))
		if not _grid.has(g): _grid[g] = PackedInt32Array()
		_grid[g].append(i)
		var k := Vector3i(floori(x / 512.0), floori(z / 512.0), int(raw[i * 6 + 5]))
		if not buckets.has(k): buckets[k] = PackedInt32Array()
		buckets[k].append(i)
	for k in buckets:
		var ids: PackedInt32Array = buckets[k]
		var c := Vector3((k.x + 0.5) * 512.0, 0, (k.y + 0.5) * 512.0)
		c.y = hf.height(c.x, c.z)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		mm.mesh = meshes[k.z]; mm.instance_count = ids.size()
		for q in ids.size():
			var i := ids[q]
			var r := raw[i * 6 + 2]
			var nrm := hf.normal(xs[i], zs[i], 4.0)
			# le bloc penche à moitié avec la pente, comme une dalle qui affleure
			var up := nrm.lerp(Vector3.UP, 0.55).normalized()
			var ax := up.cross(Vector3(sin(raw[i * 6 + 3]), 0, cos(raw[i * 6 + 3]))).normalized()
			var b := Basis(ax, up, ax.cross(up)) * Basis(Vector3.RIGHT, raw[i * 6 + 4])
			mm.set_instance_transform(q, Transform3D(b.scaled_local(Vector3.ONE * r), Vector3(xs[i], hf.height(xs[i], zs[i]) - r * 0.12, zs[i]) - c))
			var v := 0.85 + fmod(i * 0.618, 1.0) * 0.35
			mm.set_instance_custom_data(q, Color(v, v * 0.985, v * 0.97))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm; mi.material_override = mat; mi.position = c
		mi.visibility_range_end = 2600.0
		add_child(mi)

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
