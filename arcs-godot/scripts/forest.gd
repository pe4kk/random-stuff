## Forêt : 48 600 sapins aux positions réelles (relevé IGN : MNS − MNT), à facettes (tools/make_nature.py) ;
## trois niveaux de détail par carré de 128 m, plus deux niveaux très détaillés autour du skieur (tools/make_sapins.py).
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
var _near := []                     # par espèce : [multimesh très détaillé, multimesh moyen] autour du skieur
var _near_mat := []
var _slot := {}                     # sapin -> [[multimesh, rang], ...] dans ces deux-là
var _species := PackedInt32Array()
var _cu := {}
var _xf := {}                       # sapin -> transformation, gardée tant qu'il est proche
var _t_near := 0.0
var _detail := true                 # la famille choisie a des modèles de près
const R1 := 24.0
const R2 := 60.0
const SP := 4
const CAP := 160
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

## ce point est-il à l'ombre d'un arbre proche ? (1 : plein soleil)
func sunlit(p: Vector3, sun: Vector3) -> float:
	var f := Vector2(sun.x, sun.z); var up := sun.y / maxf(0.05, f.length()); f = f.normalized(); var lit := 1.0
	for id in around(Vector2(p.x, p.z) + f * 18.0, 22.0):
		var o := Vector2(xs[id] - p.x, zs[id] - p.z); var a := o.dot(f)
		if a < 0.0: continue
		var k := (p.y + a * up - _hf.height(xs[id], zs[id])) / hs[id]      # hauteur où le rayon croise l'arbre
		if k < 1.0: lit = minf(lit, smoothstep(0.6, 1.5, absf(o.cross(f)) / maxf(0.3, hs[id] * 0.17 * (1.0 - k))))
	return lit

## change la famille d'arbres sans rien reconstruire (trois niveaux de détail x quatre espèces, puis les deux niveaux de près)
func restyle(meshes: Array) -> void:
	for e in _mms: e[0].mesh = meshes[e[1] * SP + e[2]]
	_detail = meshes.size() > SP * 3
	for i in SP:
		for l in 2:
			if _detail: _near[i][l].mesh = meshes[SP * (3 + l) + i]
			else: _near[i][l].visible_instance_count = 0
	for m in [_tile_mat, _fade]: (m as ShaderMaterial).set_shader_parameter("r_in", R2 if _detail else 0.0)

## place, forme et teinte d'un sapin (l'œil les redemande souvent : _xf et _cu gardent celles des proches)
func _tree_xf(id: int) -> Transform3D:
	var h := hs[id]; var w := h * 0.56 * (0.88 + float((id * 7919) % 100) / 100.0 * 0.30)
	return Transform3D(Basis(Vector3.UP, fmod(id * 2.399, TAU)).scaled(Vector3(w, h, w)), Vector3(xs[id], _hf.height(xs[id], zs[id]) - 0.4, zs[id]))
func _tree_tint(id: int) -> Color:
	var v := 0.82 + float((id * 104729) % 100) / 100.0 * 0.32
	var x := xs[id]; var z := zs[id]      # g, b : pente du terrain au pied ; a : nuance de vert
	return Color(v, clampf((_hf.height(x + 1.5, z) - _hf.height(x - 1.5, z)) / 3.0, -1.0, 1.0), clampf((_hf.height(x, z + 1.5) - _hf.height(x, z - 1.5)) / 3.0, -1.0, 1.0), 0.95 + float((id * 13) % 10) / 90.0)

## arbres très détaillés autour de l'œil : dix à vingt à la fois, choisis huit fois par seconde
func _pick(eye: Vector3, dir: Vector3) -> void:
	var n1 := PackedInt32Array(); var n2 := PackedInt32Array(); n1.resize(SP); n2.resize(SP); var keep := {}; var cu := {}; _slot = {}
	for id in around(Vector2(eye.x, eye.z), R2 + 7.0):
		var o := Vector2(xs[id] - eye.x, zs[id] - eye.z); var d := o.length()
		if d > R2 + 7.0: continue
		var s := _species[id]; var t: Transform3D = _xf[id] if _xf.has(id) else _tree_xf(id); keep[id] = t; var c: Color = _cu[id] if _cu.has(id) else _tree_tint(id); cu[id] = c; var sl := []
		if n2[s] < CAP: _near[s][1].set_instance_transform(n2[s], t); _near[s][1].set_instance_custom_data(n2[s], c); sl.append([_near[s][1], n2[s], t]); n2[s] += 1
		if d < R1 + 6.0 and n1[s] < CAP and (d < 9.0 or o.dot(Vector2(dir.x, dir.z)) > -3.0):
			_near[s][0].set_instance_transform(n1[s], t); _near[s][0].set_instance_custom_data(n1[s], c); sl.append([_near[s][0], n1[s], t]); n1[s] += 1
		_slot[id] = sl
	for s in SP: _near[s][0].visible_instance_count = n1[s]; _near[s][1].visible_instance_count = n2[s]
	_xf = keep; _cu = cu

## secoue un sapin : il ploie dans le sens du choc puis se balance
func shake(i: int, dir: Vector2, force: float) -> void:
	for s in _shaking:
		if s.i == i: s.a = maxf(s.a, force); s.t = 0.0; return
	var csz := 128.0; var kx := clampi(floori((xs[i] + _hf.half) / csz), 0, int(2.0 * _hf.half / csz) - 1); var kz := clampi(floori((zs[i] + _hf.half) / csz), 0, int(2.0 * _hf.half / csz) - 1)
	for sp in SP:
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
		for e in _slot.get(s.i, []): e[0].set_instance_transform(e[1], Transform3D(Basis(s.ax, a) * (e[2] as Transform3D).basis, e[2].origin))

## les branches entre la caméra et le skieur s'effacent ; réservé aux carrés de forêt où ils se trouvent (le reste garde le shader simple)
func see_through(eye: Vector3, focus: Vector3) -> void:
	if _fade == null: return
	RenderingServer.global_shader_parameter_set("g_eye", eye)
	for m in [_fade] + _near_mat: m.set_shader_parameter("eye", eye); m.set_shader_parameter("focus", focus)
	var now := Time.get_ticks_msec() * 0.001
	if _detail and (now - _t_near > 0.12 or _last_eye.distance_to(eye) > 4.0): _t_near = now; _last_eye = eye; _pick(eye, (focus - eye).normalized())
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

var _last_eye := Vector3(1e6, 0, 0)
var _tile_mat: ShaderMaterial
func build(base: Material, meshes: Array) -> void:
	var mat: ShaderMaterial = base.duplicate(); mat.shader = load("res://shaders/sapin.gdshader"); _tile_mat = mat
	_mat = mat; _fade = mat.duplicate(); var sh := Shader.new()
	sh.code = (mat as ShaderMaterial).shader.code.replace("void fragment() {", FADE); _fade.shader = sh
	var plain: ShaderMaterial = mat.duplicate()
	for l in 2:
		var m: ShaderMaterial = _fade.duplicate(); m.set_shader_parameter("r_in", 0.0 if l == 0 else R1); m.set_shader_parameter("r_out", R1 if l == 0 else R2); m.set_shader_parameter("shadow_all", float(l)); _near_mat.append(m)
	for i in SP:
		var pair := []
		for l in 2:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.instance_count = CAP; mm.visible_instance_count = 0; pair.append(mm)
			var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _near_mat[l]; mi.custom_aabb = AABB(Vector3(-2100, 0, -2100), Vector3(4200, 4000, 4200))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
		_near.append(pair)
	_build(_hf, self, mat, plain, [meshes.slice(0, SP), meshes.slice(SP, SP * 2), meshes.slice(SP * 2, SP * 3)], [[0.0, 130.0], [130.0, 560.0], [560.0, 3200.0]])
	restyle(meshes)

## seuils des niveaux de détail mesurés au centre du carré ; même découpage pour tous (pas de doublons)
func _build(hf: HeightField, root: Node3D, mat: Material, plain: Material, lods: Array, ranges: Array) -> void:
	var half := hf.half
	var species := PackedInt32Array(); species.resize(count)
	var ys := PackedFloat32Array(); ys.resize(count)
	for i in count:
		ys[i] = hf.height(xs[i], zs[i])
		# quatre essences mêlées : épicéa poudré, épicéa chargé, pin cembro (plus haut), mélèze (par taches claires)
		var up := clampf((ys[i] - 1500.0) / 700.0, 0.0, 1.0); var spot := 0.5 + 0.5 * sin(xs[i] * 0.021 + 1.7 * sin(zs[i] * 0.013)) * sin(zs[i] * 0.024)
		var w0 := 0.29; var w1 := w0 + 0.31 - 0.08 * up; var w2 := w1 + 0.14 + 0.18 * up; var w3 := w2 + 0.10 + 0.26 * spot
		var q := float((i * 2654435761) % 1000) / 1000.0 * w3
		species[i] = 0 if q < w0 else (1 if q < w1 else (2 if q < w2 else 3))
	_species = species
	for lod in lods.size():
		var csz := 128.0
		var nc := int(2.0 * half / csz)
		var buckets := {}
		for i in count:
			var key := Vector3i(clampi(floori((xs[i] + half) / csz), 0, nc - 1), clampi(floori((zs[i] + half) / csz), 0, nc - 1), species[i])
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
				var t := _tree_xf(id); t.origin -= center
				mm.set_instance_transform(k, t)
				mm.set_instance_custom_data(k, _tree_tint(id))
			_mms.append([mm, lod, key.z])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat if lod == 0 else plain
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
