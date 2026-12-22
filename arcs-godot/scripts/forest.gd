## Forêt : 48 600 sapins aux positions réelles (relevé IGN : MNS − MNT), à facettes (tools/make_nature.py) ;
## trois niveaux de détail par carré de 128 m.
class_name Forest
extends Node3D

var xs := PackedFloat32Array()
var zs := PackedFloat32Array()
var hs := PackedFloat32Array()
var rs := PackedFloat32Array()
var count := 0
var _grid := {}
var _hf: HeightField
var _mms := []                      # [multimesh, niveau de détail, espèce] : pour changer de famille d'arbres en direct
const GCELL := 8.0
var _tiles := {}                    # carrés de 128 m, niveau de détail proche
var _faded := {}
var _ids := {}                      # carré et espèce -> [numéros des sapins, multimesh proche]
var _shaking := []
var _mat: Material
var _fade: ShaderMaterial
const FADE := """uniform vec3 eye;
uniform vec3 focus;
void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - eye; vec3 d = focus - eye; float l = length(d); d /= l; float a = dot(w, d);
	if (!IN_SHADOW_PASS && a < l + 0.4 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < 0.94 * (1.0 - smoothstep(0.9, 1.8, length(w - d * a)))) discard;"""

func _init(path: String, hf: HeightField, mask: Mask) -> void:
	var raw := FileAccess.get_file_as_bytes(path).to_float32_array()
	raw.append_array(FileAccess.get_file_as_bytes("res://data/groves.f32").to_float32_array())      # bosquets d'altitude (tools/place_rocks.py)
	count = raw.size() / 3
	xs.resize(count); zs.resize(count); hs.resize(count); rs.resize(count)
	for i in count:
		xs[i] = raw[i * 3]; zs[i] = raw[i * 3 + 1]; hs[i] = minf(raw[i * 3 + 2], 30.0)
		rs[i] = clampf(hs[i] * 0.14, 0.35, 1.3)          # tronc et branches basses serrées : là, on ne passe pas
		var k := Vector2i(floori(xs[i] / GCELL), floori(zs[i] / GCELL))
		if not _grid.has(k): _grid[k] = PackedInt32Array()
		_grid[k].append(i)
	_hf = hf

## sapin le plus « pénétré » autour d'un point
func nearest(x: float, z: float, r: float) -> Dictionary:
	var best := -1
	var bd := r
	var brad := 0.0
	var bscore := INF
	for i in range(floori((x - r - 3.0) / GCELL), floori((x + r + 3.0) / GCELL) + 1):
		for j in range(floori((z - r - 3.0) / GCELL), floori((z + r + 3.0) / GCELL) + 1):
			var a: PackedInt32Array = _grid.get(Vector2i(i, j), PackedInt32Array())
			for id in a:
				var d := Vector2(xs[id] - x, zs[id] - z).length()
				var score := d - rs[id]
				if score < bscore:
					bscore = score; best = id; bd = d; brad = rs[id]
	return {"i": best, "d": bd, "rad": brad}

## sapins dont le pied est à moins de r (large) d'un point
func around(p: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(floori((p.x - r) / GCELL), floori((p.x + r) / GCELL) + 1):
		for j in range(floori((p.y - r) / GCELL), floori((p.y + r) / GCELL) + 1):
			if _grid.has(Vector2i(i, j)): out.append_array(_grid[Vector2i(i, j)])
	return out

## change la famille d'arbres sans rien reconstruire (neuf modèles : trois niveaux de détail x trois espèces)
func restyle(meshes: Array) -> void:
	for e in _mms: e[0].mesh = meshes[e[1] * 3 + e[2]]

## secoue un sapin : il ploie dans le sens du choc puis se balance
func shake(i: int, dir: Vector2, force: float) -> void:
	for s in _shaking:
		if s.i == i: s.a = maxf(s.a, force); s.t = 0.0; return
	var csz := 128.0; var kx := clampi(floori((xs[i] + _hf.half) / csz), 0, int(2.0 * _hf.half / csz) - 1); var kz := clampi(floori((zs[i] + _hf.half) / csz), 0, int(2.0 * _hf.half / csz) - 1)
	for sp in 3:
		var e: Array = _ids.get(Vector3i(kx, kz, sp), [])
		if e.is_empty(): continue
		var k: int = (e[0] as PackedInt32Array).find(i)
		if k >= 0: _shaking.append({"i": i, "mm": e[1], "k": k, "t0": (e[1] as MultiMesh).get_instance_transform(k), "a": force, "t": 0.0, "ax": Vector3(dir.y, 0, -dir.x)}); return

func frame(dt: float) -> void:
	for n in range(_shaking.size() - 1, -1, -1):
		var s: Dictionary = _shaking[n]; s.t += dt
		var a: float = s.a * 0.075 * exp(-s.t * 2.2) * sin(s.t * (5.0 + 40.0 / maxf(4.0, hs[s.i])) + 0.6) * minf(1.0, s.t * 12.0); var t: Transform3D = s.t0
		if s.t > 2.6: a = 0.0; _shaking.remove_at(n)
		s.mm.set_instance_transform(s.k, Transform3D(Basis(s.ax, a) * t.basis, t.origin))

## les branches entre la caméra et le skieur s'effacent ; réservé aux carrés de forêt où ils se trouvent (le reste garde le shader simple)
func see_through(eye: Vector3, focus: Vector3) -> void:
	if _fade == null: return
	_fade.set_shader_parameter("eye", eye); _fade.set_shader_parameter("focus", focus)
	var want := {}
	for p in [eye, focus, eye + (focus - eye).normalized() * -4.0, focus + Vector3(4, 0, 0), focus - Vector3(4, 0, 0), focus + Vector3(0, 0, 4), focus - Vector3(0, 0, 4)]:
		want[Vector2i(floori((p.x + _hf.half) / 128.0), floori((p.z + _hf.half) / 128.0))] = true
	for k in _faded:
		if not want.has(k):
			for m in _tiles.get(k, []): m.material_override = _mat
	for k in want:
		if not _faded.has(k):
			for m in _tiles.get(k, []): m.material_override = _fade
	_faded = want

func build(mat: Material, meshes: Array) -> void:
	_mat = mat; _fade = mat.duplicate(); var sh := Shader.new()
	sh.code = (mat as ShaderMaterial).shader.code.replace("void fragment() {", FADE); _fade.shader = sh
	_build(_hf, self, mat, [meshes.slice(0, 3), meshes.slice(3, 6), meshes.slice(6, 9)], [[0.0, 130.0], [130.0, 560.0], [560.0, 3200.0]])

## seuils des niveaux de détail mesurés au centre du carré ; même découpage pour tous (pas de doublons)
func _build(hf: HeightField, root: Node3D, mat: Material, lods: Array, ranges: Array) -> void:
	var half := hf.half
	var species := PackedInt32Array(); species.resize(count)
	var ys := PackedFloat32Array(); ys.resize(count)
	for i in count:
		ys[i] = hf.height(xs[i], zs[i])
		var pin := clampf((ys[i] - 1850.0) / 400.0, 0.0, 0.6)
		species[i] = 2 if float((i * 2654435761) % 1000) / 1000.0 < pin else i % 2
	for lod in lods.size():
		var csz := 128.0
		var nc := int(2.0 * half / csz)
		var buckets := {}
		for i in count:
			var key := Vector3i(clampi(floori((xs[i] + half) / csz), 0, nc - 1), clampi(floori((zs[i] + half) / csz), 0, nc - 1), species[i] if lod < 2 else 0)
			if not buckets.has(key): buckets[key] = PackedInt32Array()
			buckets[key].append(i)
		for key in buckets:
			var ids: PackedInt32Array = buckets[key]
			var center := Vector3(-half + (key.x + 0.5) * csz, 0, -half + (key.y + 0.5) * csz)
			center.y = hf.height(center.x, center.z)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = lods[lod][key.z]
			mm.instance_count = ids.size()
			for k in ids.size():
				var id := ids[k]
				var h := hs[id]
				var w := h * (0.62 if species[id] == 2 else 0.5) * (1.0 + float((id * 7919) % 100) / 100.0 * 0.35)
				var b := Basis(Vector3.UP, fmod(id * 2.399, TAU)).scaled(Vector3(w, h, w))
				var p := Vector3(xs[id], ys[id] - 0.4, zs[id]) - center
				mm.set_instance_transform(k, Transform3D(b, p))
				var v := 0.82 + float((id * 104729) % 100) / 100.0 * 0.32
				mm.set_instance_custom_data(k, Color(v, v * (0.95 + float((id * 13) % 10) / 90.0), v * 0.98, 1.0))
			_mms.append([mm, lod, key.z])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = center
			mmi.visibility_range_begin = ranges[lod][0]
			mmi.visibility_range_end = ranges[lod][1]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ranges[lod][0] < 500.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)
			if lod == 0:
				var kt := Vector2i(key.x, key.y)
				if not _tiles.has(kt): _tiles[kt] = []
				_tiles[kt].append(mmi)
				_ids[key] = [ids, mm]
