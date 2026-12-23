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
const GCELL := 8.0
var _tiles := {}                    # carré de 128 m -> {a, b : rangs de ses sapins, runs : morceaux par coin et par espèce, mi : niveau « loin »}
var _faded := []
var _shaking := []
var _mat: ShaderMaterial
var _fade: ShaderMaterial
var _near := []                     # par espèce : cinq multimesh autour du skieur (voir _pick)
var _near_mat := []
var cast_mat: ShaderMaterial
var _detail := true                 # la famille choisie a des modèles de près
const R1 := 24.0
const R2 := 60.0
const SP := 4
const CAP := 256
const RS := 999.0                   # au-delà, l'ombre d'un arbre de près viendrait du modèle « tuile » (32 : deux fois moins de triangles d'ombre, mais le dessin des ombres change un peu)
var sun: DirectionalLight3D
const FADE := """uniform vec3 eye;
uniform vec3 focus;
void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - eye; vec3 d = focus - eye; float l = length(d); d /= l; float a = dot(w, d);
	if (!IN_SHADOW_PASS && a < l + 0.4 && v_h < 1.02 * (1.0 - smoothstep(0.9, 2.1, length(w - d * a)))) discard;"""
# rameaux tout proches : le bord des palmes est découpé en aiguilles (UV : mètres le long du rameau et en travers, voir tools/make_sapins.py)
const NEEDLES := """if (UV.x > -1.0) { float ph = (UV.x - UV.y * 1.1) / 0.034, fw = max(fwidth(ph), 0.001), t = abs(fract(ph) - 0.5) * 2.0, cut = mix(0.66, 1.05, smoothstep(0.12, 0.42, fw)); if (UV.y > 0.007 && t > cut) discard; }"""

# ombre des arbres proches : la place des sommets de sapin.gdshader, rien d'autre
const CAST := """shader_type spatial;
global uniform vec3 g_eye;
uniform float r_out = 60.0;
void vertex() {
	vec2 off = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xz; VERTEX.y += dot(INSTANCE_CUSTOM.gb, off) / length(MODEL_MATRIX[1].xyz) * (1.0 - smoothstep(0.055, 0.075, VERTEX.y));
	if (distance(MODEL_MATRIX[3].xz, g_eye.xz) >= r_out) VERTEX = vec3(0.0);
}"""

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
	_meshes = meshes
	for l in 2: _fuse(meshes.slice(SP * (l + 1), SP * (l + 2)), _far_mesh[l], _far_mat[l])
	for t in _open.values():
		for e in t.groups: e.mm.mesh = meshes[e.sp]
	_detail = meshes.size() > SP * 3
	for i in SP:
		for q in 5:
			if _detail:
				var me: Mesh = meshes[SP * [4, 4, 4, 0, 3][q] + i]; var weld: Mesh = me.shadow_mesh if me is ArrayMesh and q in [1, 2] else null
				_near[i * 5 + q].mesh = weld if weld != null else me
			else: _near[i * 5 + q].visible_instance_count = 0
	for m in [_mat, _fade]: (m as ShaderMaterial).set_shader_parameter("r_in", R2 if _detail else 0.0)
	for i in _near_was.size(): _near_was[i] = PackedInt32Array()
	_last_eye = Vector3(1e6, 0, 0); _more = true
	for o in _open.values(): o.near = true

## quatre modèles dans une table lue par le shader (sapin_loin.gdshader) : un carré de forêt = un appel de dessin
func _fuse(four: Array, out: ArrayMesh, mat: ShaderMaterial) -> void:
	var arrs := four.map(func(m): return (m as Mesh).surface_get_arrays(0)); var n := 0; var box := AABB()
	for k in SP: n = maxi(n, arrs[k][Mesh.ARRAY_VERTEX].size()); box = four[k].get_aabb() if k == 0 else box.merge(four[k].get_aabb())
	var t := PackedFloat32Array(); t.resize(n * SP * 8)
	for k in SP:
		var v: PackedVector3Array = arrs[k][Mesh.ARRAY_VERTEX]; var nr: PackedVector3Array = arrs[k][Mesh.ARRAY_NORMAL]; var c: PackedColorArray = arrs[k][Mesh.ARRAY_COLOR]
		for i in v.size():
			var o := (k * 2 * n + i) * 4; var q := o + n * 4
			t[o] = v[i].x; t[o + 1] = v[i].y; t[o + 2] = v[i].z; t[o + 3] = c[i].r8 + c[i].g8 * 256 + c[i].b8 * 65536
			t[q] = nr[i].x; t[q + 1] = nr[i].y; t[q + 2] = nr[i].z
	mat.set_shader_parameter("table", ImageTexture.create_from_image(Image.create_from_data(n, SP * 2, false, Image.FORMAT_RGBAF, t.to_byte_array())))
	var arr := []; arr.resize(Mesh.ARRAY_MAX); var p := PackedVector3Array(); p.resize(n); arr[Mesh.ARRAY_VERTEX] = p
	out.clear_surfaces(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); out.custom_aabb = box

## place, forme et teinte d'un sapin
func _tree_xf(id: int) -> Transform3D:
	var o := _rank[id] * 16
	return Transform3D(Vector3(_buf[o], _buf[o + 4], _buf[o + 8]), Vector3(_buf[o + 1], _buf[o + 5], _buf[o + 9]), Vector3(_buf[o + 2], _buf[o + 6], _buf[o + 10]), Vector3(_buf[o + 3], _buf[o + 7], _buf[o + 11]))

## arbres très détaillés autour de l'œil : choisis dès que l'œil a bougé de 3 m ou tourné de 12°.
## Par espèce, cinq groupes : 0 moyen vu, sans ombre ; 1 son ombre ; 2 ombre d'un arbre hors champ ; 3 ombre au modèle « tuile » (au-delà de RS) ; 4 très détaillé.
## Les ombres 1 et 2 passent par la forme soudée du même modèle (trois fois moins de sommets) et par un shader sans pixels à trier : même ombre, moins cher.
## Un arbre hors champ dont l'ombre ne peut pas entrer dans l'image n'est pas envoyé du tout.
func _pick(eye: Vector3, dir: Vector3) -> void:
	if _more or Vector2(eye.x - _at.x, eye.z - _at.y).length_squared() > 36.0: _stream(eye)
	var far := R2 + 7.0; var far2 := far * far; var near2 := (R1 + 6.0) * (R1 + 6.0); var cast2 := RS * RS; var half := _hf.half
	# champ de vision vu de dessus, élargi de 15° et de M mètres : f.q > -M et |r.q| < T f.q + M
	const M := 9.0
	var flat := Vector2(dir.x, dir.z); var c := flat.length(); var f := flat / maxf(c, 0.001); var tv := 1.0; var th := 1.8; var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null: tv = tan(deg_to_rad(cam.fov) * 0.5); var sz := get_viewport().get_visible_rect().size; th = tv * sz.x / maxf(1.0, sz.y)
	var open := c - absf(dir.y) * tv; var ang := atan(th / open) + 0.26 if open > 0.15 else PI
	var all := ang > 1.45; var T := tan(minf(ang, 1.45))
	var l := Vector2.ZERO if sun == null else -Vector2(sun.global_basis.z.x, sun.global_basis.z.z).normalized()      # sens des ombres
	var b0 := l.dot(f); var b1 := T * b0 - (l.y * f.x - l.x * f.y); var b2 := T * b0 + (l.y * f.x - l.x * f.y)
	_casters(eye, f, 1e9 if all else T, l)
	if not _detail: return      # familles sans modèles de près : les carrés, eux, gardent des ombres à jour
	for ids in _near_ids: ids.clear()
	for tz in range(floori((eye.z - _hf.cz - far + half) / TILE), floori((eye.z - _hf.cz + far + half) / TILE) + 1):
		for tx in range(floori((eye.x - _hf.cx - far + half) / TILE), floori((eye.x - _hf.cx + far + half) / TILE) + 1):
			var t: Dictionary = _tiles.get(Vector2i(tx, tz), NONE)
			for g: PackedInt32Array in t.get("runs", []):      # [espèce, premier, dernier + 1, x, z] par coin de carré
				var bx := g[3]; var bz := g[4]
				if bx > eye.x + far or bx + SUB < eye.x - far or bz > eye.z + far or bz + SUB < eye.z - far: continue
				var s := g[0] * 5
				for k in range(g[1], g[2]):
					var ox := _px[k] - eye.x; var oz := _pz[k] - eye.z; var d2 := ox * ox + oz * oz
					if d2 > far2: continue
					var a := ox * f.x + oz * f.y; var w := oz * f.x - ox * f.y
					if all or (a > -M and absf(w) < T * maxf(a, 0.0) + M):
						if d2 < near2: _near_ids[s + 4].append(k)
						_near_ids[s].append(k); _near_ids[s + (1 if d2 < cast2 else 3)].append(k)
						continue
					if l != Vector2.ZERO:                     # demi-droite d'ombre contre les trois bords du champ
						var lo := 0.0; var hi := 1e9; var p0 := a + M; var p1 := T * a - w + M; var p2 := T * a + w + M
						if p0 < 0.0: lo = maxf(lo, -p0 / b0) if b0 > 0.0 else 1e10
						elif b0 < 0.0: hi = minf(hi, -p0 / b0)
						if p1 < 0.0: lo = maxf(lo, -p1 / b1) if b1 > 0.0 else 1e10
						elif b1 < 0.0: hi = minf(hi, -p1 / b1)
						if p2 < 0.0: lo = maxf(lo, -p2 / b2) if b2 > 0.0 else 1e10
						elif b2 < 0.0: hi = minf(hi, -p2 / b2)
						if lo > hi: continue
					_near_ids[s + (2 if d2 < cast2 else 3)].append(k)
	for q in _near_ids.size():
		var ids := _near_ids[q]; var n := mini(ids.size(), CAP); var mm: MultiMesh = _near[q]
		if n == 0:
			if mm.visible_instance_count != 0: mm.visible_instance_count = 0; _near_was[q] = PackedInt32Array()
			continue
		if ids == _near_was[q]: continue      # mêmes arbres qu'au choix précédent
		_near_was[q] = ids.duplicate()
		var b := PackedFloat32Array(); var lo := Vector3(INF, INF, INF); var hi := -lo
		for k in n:
			var o := ids[k] * 16; b.append_array(_buf.slice(o, o + 16))
			var p := Vector3(_buf[o + 3], _buf[o + 7], _buf[o + 11]); lo = lo.min(p); hi = hi.max(p + Vector3(0, _buf[o + 5], 0))
		b.resize(CAP * 16); mm.buffer = b; mm.visible_instance_count = n
		for z in _shaking:      # un arbre en train de se balancer garde sa pose
			var r := ids.find(z.r)
			if r >= 0 and r < n and z.has("now"): mm.set_instance_transform(r, z.now)
		_near_mi[q].custom_aabb = AABB(lo, hi - lo).grow(REACH)

## carrés dont l'ombre ne peut pas tomber dans le champ : ils ne la projettent plus (Godot les gardait dans les quatre passes d'ombre dès qu'ils étaient du côté du soleil)
func _casters(eye: Vector3, f: Vector2, T: float, l: Vector2) -> void:
	if l == Vector2.ZERO: return
	if l.distance_squared_to(_sun_way) > 1e-6: _sun_way = l; _reach.clear(); _cast_t = 0.0
	if _cast_at.distance_squared_to(eye) < 64.0 and _cast_dir.dot(f) > 0.978 and _cast_t == T: return
	_cast_at = eye; _cast_dir = f; _cast_t = T
	const M := 110.0                    # demi-diagonale d'un carré, plus de la marge
	var G := M * sqrt(1.0 + T * T)
	var b0 := l.dot(f); var b1 := T * b0 - (l.y * f.x - l.x * f.y); var b2 := T * b0 + (l.y * f.x - l.x * f.y); var c := _tile_of(eye.x, eye.z); var half := _hf.half
	for tz in range(c.y - 5, c.y + 6):
		for tx in range(c.x - 5, c.x + 6):
			var k := Vector2i(tx, tz); var t: Dictionary = _tiles.get(k, NONE)
			if not t.has("mi"): continue
			var ox := (tx + 0.5) * TILE - half + _hf.cx - eye.x; var oz := (tz + 0.5) * TILE - half + _hf.cz - eye.z; var on := true
			if T < 1e8:
				if not _reach.has(k): _reach[k] = _shadow_reach(k, l)
				var a := ox * f.x + oz * f.y; var w := oz * f.x - ox * f.y; var lo := 0.0; var hi: float = _reach[k]; var p0 := a + M; var p1 := T * a - w + G; var p2 := T * a + w + G
				if p0 < 0.0: lo = maxf(lo, -p0 / b0) if b0 > 0.0 else 1e10
				elif b0 < 0.0: hi = minf(hi, -p0 / b0)
				if p1 < 0.0: lo = maxf(lo, -p1 / b1) if b1 > 0.0 else 1e10
				elif b1 < 0.0: hi = minf(hi, -p1 / b1)
				if p2 < 0.0: lo = maxf(lo, -p2 / b2) if b2 > 0.0 else 1e10
				elif b2 < 0.0: hi = minf(hi, -p2 / b2)
				on = lo <= hi
			if t.on == on: continue
			t.on = on; var how := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; t.mi.cast_shadow = how
			if _open.has(k):
				for g in _open[k].groups: g.mi.cast_shadow = how

## jusqu'où peut aller l'ombre des arbres d'un carré : dès que le rayon rasant passe sous le point le plus bas du terrain, il n'y a plus rien à ombrer
func _shadow_reach(k: Vector2i, l: Vector2) -> float:
	var sl := sun.global_basis.z; var fall := sl.y / maxf(0.01, Vector2(sl.x, sl.z).length()); var top: float = _tiles[k].top; var n := int(_hf.half * 2.0 / 64.0)
	if _low.is_empty():
		_low.resize(n * n)
		for j in n: for i in n: _low[j * n + i] = _hf.base((i + 0.5) * 64.0 - _hf.half + _hf.cx, (j + 0.5) * 64.0 - _hf.half + _hf.cz)
	var d := 0.0
	while d < 700.0:
		var cx := floori(k.x * 2.0 + 0.5 + l.x * d / 64.0); var cz := floori(k.y * 2.0 + 0.5 + l.y * d / 64.0); var low := INF
		for j in range(maxi(cz - 1, 0), mini(cz + 3, n)):
			for i in range(maxi(cx - 1, 0), mini(cx + 3, n)): low = minf(low, _low[j * n + i])
		if top - maxf(0.0, d - 91.0) * fall < low - 30.0: return d      # 30 m : marge pour le relief entre deux points
		d += 32.0
	return d

## niveau « tuile » (moins de 200 m) : créé à l'approche, rendu au loin ; un seul groupe par image (see_through), sauf urgence
func _stream(eye: Vector3) -> void:
	var half := _hf.half; var e := Vector2(eye.x - _hf.cx + half, eye.z - _hf.cz + half); _at = Vector2(eye.x, eye.z); _more = false
	for r in 4:      # d'abord ce qui se voit déjà
		for tz in range(floori(e.y / TILE) - r, floori(e.y / TILE) + r + 1):
			for tx in range(floori(e.x / TILE) - r, floori(e.x / TILE) + r + 1):
				if maxi(absi(tx - floori(e.x / TILE)), absi(tz - floori(e.y / TILE))) != r: continue
				var key := Vector2i(tx, tz)
				if not _tiles.has(key): continue
				var d := e.distance_to(Vector2(tx + 0.5, tz + 0.5) * TILE)
				if d > SHOW0 + 150.0: continue
				if not _open.has(key): _open[key] = {"groups": [], "near": true}
				if d < SHOW0 + 92.0: _grow(key, 99)
				elif not _growing.has(key) and _open[key].groups.size() < _tiles[key].runs.size(): _growing.append(key)
	for key in _open.keys():
		var c := Vector2(key.x + 0.5, key.y + 0.5) * TILE
		if e.distance_to(c) > SHOW0 + 230.0:
			for g in _open[key].groups: g.mi.queue_free()
			_open.erase(key); continue
		# le tramage qui passe la main aux arbres détaillés ne sert qu'aux carrés proches ; ailleurs, le même shader sans discard
		var near := _detail and e.distance_to(c) < R2 + 12.0 + TILE * 0.71; var o: Dictionary = _open[key]
		if not near and not o.near: continue
		o.near = near
		for g in o.groups:
			var b: Rect2 = g.box; var q := Vector2(clampf(eye.x, b.position.x, b.end.x), clampf(eye.z, b.position.y, b.end.y))
			g.near = near and q.distance_squared_to(_at) < (R2 + 12.0) * (R2 + 12.0)
			var m: Material = _fade if g.faded else (_mat if g.near else _plain)
			if g.mi.material_override != m: g.mi.material_override = m

func _grow(key: Vector2i, n: int) -> void:
	var t: Dictionary = _tiles[key]; var groups: Array = _open[key].groups
	for k in range(groups.size(), mini(groups.size() + n, t.runs.size())):
		var g: PackedInt32Array = t.runs[k]
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = _meshes[g[0]]; mm.instance_count = g[2] - g[1]
		mm.set_instance_transform(0, Transform3D()); mm.buffer = _buf.slice(g[1] * 16, g[2] * 16)      # premier appel : garde une copie côté processeur (secousses sans relire la carte)
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _plain; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if t.on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
		RenderingServer.instance_set_visibility_parent(mi.get_instance(), t.mi.get_instance())      # visible exactement quand le niveau suivant se cache
		groups.append({"mm": mm, "mi": mi, "sp": g[0], "a": g[1], "b": g[2], "box": Rect2(g[3], g[4], SUB, SUB), "near": false, "faded": false})

## secoue un sapin : il ploie dans le sens du choc puis se balance
func shake(i: int, dir: Vector2, force: float) -> void:
	for s in _shaking:
		if s.i == i: s.a = maxf(s.a, force); s.t = 0.0; return
	if i >= _rank.size(): return
	var k := _rank[i]; var t0 := _tree_xf(i)
	for g in _open.get(_tile_of(xs[i], zs[i]), {"groups": []}).groups:
		if k >= g.a and k < g.b: _shaking.append({"i": i, "r": k, "mm": g.mm, "k": k - g.a, "t0": t0, "a": force, "t": 0.0, "ax": Vector3(dir.y, 0, -dir.x)}); return

func frame(dt: float) -> void:
	for n in range(_shaking.size() - 1, -1, -1):
		var s: Dictionary = _shaking[n]; s.t += dt
		var a: float = s.a * 0.075 * exp(-s.t * 2.2) * sin(s.t * (5.0 + 40.0 / maxf(4.0, hs[s.i])) + 0.6) * minf(1.0, s.t * 12.0); var t: Transform3D = s.t0
		if s.t > 2.6: a = 0.0; _shaking.remove_at(n)
		var now := Transform3D(Basis(s.ax, a) * t.basis, t.origin)
		s.now = now
		if is_instance_valid(s.mm): s.mm.set_instance_transform(s.k, now)
		for q in _near_ids.size():
			var r := _near_was[q].find(s.r)
			if r >= 0 and r < CAP: _near[q].set_instance_transform(r, now)

func _tile_of(x: float, z: float) -> Vector2i:
	var n := int(2.0 * _hf.half / TILE) - 1
	return Vector2i(clampi(floori((x - _hf.cx + _hf.half) / TILE), 0, n), clampi(floori((z - _hf.cz + _hf.half) / TILE), 0, n))

## les branches entre la caméra et le skieur s'effacent ; réservé aux carrés de forêt où ils se trouvent (le reste garde le shader simple)
func see_through(eye: Vector3, focus: Vector3) -> void:
	if _fade == null: return
	RenderingServer.global_shader_parameter_set("g_eye", eye)
	for m in _eye_mats: m.set_shader_parameter("eye", eye); m.set_shader_parameter("focus", focus)
	var cam := get_viewport().get_camera_3d(); var dir := -cam.global_basis.z if cam != null else (focus - eye).normalized()
	if not _growing.is_empty():
		var key: Vector2i = _growing[0]
		if _open.has(key): _grow(key, 1)
		if not _open.has(key) or _open[key].groups.size() == _tiles[key].runs.size(): _growing.pop_front()
	if sun != null and not sun.global_basis.z.is_equal_approx(_last_sun): _last_sun = sun.global_basis.z; _reach.clear(); _cast_t = 0.0; _more = true      # l'ambiance a changé
	if _more or _last_eye.distance_squared_to(eye) > 9.0 or _last_dir.dot(dir) < 0.978 or absf(_last_fov - (cam.fov if cam != null else 0.0)) > 6.0: _last_eye = eye; _last_dir = dir; _last_fov = cam.fov if cam != null else 0.0; _pick(eye, dir)
	var a := Vector2(minf(eye.x, focus.x), minf(eye.z, focus.z)) - Vector2(5, 5); var b := Vector2(maxf(eye.x, focus.x), maxf(eye.z, focus.z)) + Vector2(5, 5)
	var box := Rect2(a, b - a); var k0 := _tile_of(a.x, a.y); var k1 := _tile_of(b.x, b.y)
	for g in _faded:
		if not is_instance_valid(g.mi): continue
		if not box.intersects(g.box): g.faded = false; g.mi.material_override = _mat if g.near else _plain
	_faded.clear()
	for z in range(k0.y, k1.y + 1):
		for x in range(k0.x, k1.x + 1):
			for g in _open.get(Vector2i(x, z), NONE).groups:
				if not box.intersects(g.box): continue
				if not g.faded: g.faded = true; g.mi.material_override = _fade
				_faded.append(g)

const NONE := {"groups": []}
const TILE := 128.0
const SUB := 64.0                   # le niveau « tuile » est découpé plus fin : moins d'arbres hors champ et dans les passes d'ombre
const SHOW0 := 200.0
const REACH := 14.0                 # demi-largeur d'un grand arbre, avec de la marge
var _buf := PackedFloat32Array()    # 16 nombres par sapin (repère, teinte), rangés par carré de 512 m, de 128 m, de SUB, puis par espèce
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _rank := PackedInt32Array()     # numéro du sapin -> rang dans _buf
var _open := {}                     # carrés dont le niveau « tuile » existe
var _meshes := []
var _near_mi := []
var _near_ids: Array[PackedInt32Array] = []
var _near_was: Array[PackedInt32Array] = []
var _plain: ShaderMaterial
var _far_mesh: Array[ArrayMesh] = []
var _far_mat: Array[ShaderMaterial] = []
var _eye_mats := []
var _sun_way := Vector2.ZERO
var _reach := {}
var _cast_at := Vector3(1e6, 0, 0)
var _cast_dir := Vector2.ZERO
var _cast_t := 0.0
var _low := PackedFloat32Array()    # altitude d'un point tous les 64 m (portée des ombres)
var _at := Vector2(1e6, 0)          # endroit du dernier _stream
var _more := true                   # tout revoir au prochain choix
var _growing := []                  # carrés en cours de création
var _last_eye := Vector3(1e6, 0, 0)
var _last_dir := Vector3.ZERO
var _last_fov := 0.0
var _last_sun := Vector3.ZERO
func build(base: Material, meshes: Array) -> void:
	_mat = base.duplicate(); _mat.shader = load("res://shaders/sapin.gdshader")
	_fade = _mat.duplicate(); var sh := Shader.new(); sh.code = _mat.shader.code.replace("void fragment() {", FADE); _fade.shader = sh
	_plain = _mat.duplicate(); var sp := Shader.new(); sp.code = _mat.shader.code.replace("if (v_h >= v_show.x || v_h < v_show.y) VERTEX = vec3(0.0);", ""); _plain.shader = sp
	_eye_mats = [_fade]
	for l in 2:
		var m: ShaderMaterial = _fade.duplicate(); m.set_shader_parameter("r_in", 0.0 if l == 0 else R1); m.set_shader_parameter("r_out", R1 if l == 0 else R2); m.set_shader_parameter("shadow_all", float(l)); if l == 0: var near := Shader.new(); near.code = sh.code.replace("//AIGUILLES", NEEDLES); m.shader = near
		_near_mat.append(m); _eye_mats.append(m)
	cast_mat = ShaderMaterial.new(); cast_mat.shader = Shader.new(); cast_mat.shader.code = CAST; cast_mat.set_shader_parameter("r_out", R2)
	for i in SP:
		for q in 5:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.instance_count = CAP; mm.set_instance_transform(0, Transform3D()); mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = cast_mat if q in [1, 2] else _near_mat[0 if q == 4 else 1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if q in [1, 2, 3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
			_near.append(mm); _near_mi.append(mi); _near_ids.append(PackedInt32Array()); _near_was.append(PackedInt32Array())
	var far := ShaderMaterial.new(); far.shader = load("res://shaders/sapin_loin.gdshader"); far.set_shader_parameter("sun_core", base.get_shader_parameter("sun_core"))
	for l in 2: _far_mesh.append(ArrayMesh.new()); _far_mat.append(far.duplicate())
	_meshes = meshes; _layout(); restyle(meshes)
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		t.mi = _far_group(t.a, t.b, 0, SHOW0, 560.0)
		var far_mi := _far_group(t.a, t.b, 1, 560.0, 3200.0)
		RenderingServer.instance_set_visibility_parent(t.mi.get_instance(), far_mi.get_instance())      # un niveau s'affiche quand le suivant se cache : ni trou ni doublon

## arbres a..b, toutes espèces, en un seul groupe
func _far_group(a: int, b: int, l: int, from: float, to: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = _far_mesh[l]; mm.instance_count = b - a; mm.buffer = _buf.slice(a * 16, b * 16)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _far_mat[l]; mi.visibility_range_begin = from; mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
	return mi

## range les sapins par carrés et calcule une fois pour toutes leur place et leur teinte (gardé dans user:// : 0,6 s au premier lancement seulement)
func _layout() -> void:
	var hf := _hf; var half := hf.half; var n := int(2.0 * half / TILE); var m := int(TILE / SUB)
	var key := "%d %d %d %d" % [LAYOUT, count, hash(xs) ^ hash(zs) * 31 ^ hash(hs) * 961, hash(hf.data) ^ hash(hf._bd)]; var order: PackedInt64Array; var f := FileAccess.open(CACHE, FileAccess.READ)
	if f != null and f.get_pascal_string() == key:
		order = f.get_buffer(count * 8).to_int64_array(); _buf = f.get_buffer(count * 64).to_float32_array()
	if _buf.size() != count * 16:
		order.resize(count); var ys := PackedFloat32Array(); ys.resize(count)
		for i in count:
			var x := xs[i]; var z := zs[i]; ys[i] = hf.height(x, z)
			# quatre essences mêlées : épicéa poudré, épicéa chargé, pin cembro (plus haut), mélèze (par taches claires)
			var up := clampf((ys[i] - 1500.0) / 700.0, 0.0, 1.0); var spot := 0.5 + 0.5 * sin(x * 0.021 + 1.7 * sin(z * 0.013)) * sin(z * 0.024)
			var w0 := 0.29; var w1 := w0 + 0.31 - 0.08 * up; var w2 := w1 + 0.14 + 0.18 * up; var w3 := w2 + 0.10 + 0.26 * spot
			var q := float((i * 2654435761) % 1000) / 1000.0 * w3; var sp := 0 if q < w0 else (1 if q < w1 else (2 if q < w2 else 3))
			var t := _tile_of(x, z); var ux := clampi(floori((x - hf.cx + half - t.x * TILE) / SUB), 0, m - 1); var uz := clampi(floori((z - hf.cz + half - t.y * TILE) / SUB), 0, m - 1)
			order[i] = ((((((t.y / 4) * 1024 + t.x / 4) * 16 + (t.y % 4) * 4 + t.x % 4) * 16 + uz * 4 + ux) * 4 + sp) << 24) + i
		order.sort(); _buf.resize(count * 16)
		for r in count:
			var id := order[r] & 0xffffff; var sp := (order[r] >> 24) & 3; var x := xs[id]; var z := zs[id]; var h := hs[id]; var o := r * 16
			var w := h * 0.56 * (0.88 + float((id * 7919) % 100) / 100.0 * 0.30); var b := Basis(Vector3.UP, fmod(id * 2.399, TAU)).scaled(Vector3(w, h, w))
			_buf[o] = b.x.x; _buf[o + 1] = b.y.x; _buf[o + 2] = b.z.x; _buf[o + 3] = x; _buf[o + 4] = b.x.y; _buf[o + 5] = b.y.y; _buf[o + 6] = b.z.y; _buf[o + 7] = ys[id] - 0.4; _buf[o + 8] = b.x.z; _buf[o + 9] = b.y.z; _buf[o + 10] = b.z.z; _buf[o + 11] = z
			# teinte ; pente du terrain au pied ; nuance de vert. Les signes de la première et de la dernière disent l'espèce aux modèles de loin
			_buf[o + 12] = (0.82 + float((id * 104729) % 100) / 100.0 * 0.32) * (-1.0 if sp & 1 else 1.0)
			_buf[o + 13] = clampf((hf.height(x + 1.5, z) - hf.height(x - 1.5, z)) / 3.0, -1.0, 1.0); _buf[o + 14] = clampf((hf.height(x, z + 1.5) - hf.height(x, z - 1.5)) / 3.0, -1.0, 1.0)
			_buf[o + 15] = (0.95 + float((id * 13) % 10) / 90.0) * (-1.0 if sp & 2 else 1.0)
		f = FileAccess.open(CACHE, FileAccess.WRITE)
		if f != null: f.store_pascal_string(key); f.store_buffer(order.to_byte_array()); f.store_buffer(_buf.to_byte_array()); f.close()
	_rank.resize(count); _px.resize(count); _pz.resize(count); var last := -1; var t := {}
	for r in count:
		var e := order[r]; _rank[e & 0xffffff] = r; _px[r] = _buf[r * 16 + 3]; _pz[r] = _buf[r * 16 + 11]
		var tall := _buf[r * 16 + 7] + _buf[r * 16 + 5]
		var g := e >> 24
		if g == last: t.top = maxf(t.top, tall); continue
		if last >= 0: t.runs[-1][2] = r
		if g >> 6 != last >> 6 or last < 0:
			if last >= 0: t.b = r
			var q := g >> 6; var k := Vector2i(((q >> 4) & 1023) * 4 + (q & 3), (q >> 14) * 4 + ((q >> 2) & 3)); t = {"a": r, "b": count, "runs": [], "mi": null, "on": true, "top": -INF}; _tiles[k] = t; t.k = k
		t.top = maxf(t.top, tall)
		t.runs.append(PackedInt32Array([g & 3, r, count, roundi(t.k.x * TILE - half + hf.cx + ((g >> 2) & 3) * SUB), roundi(t.k.y * TILE - half + hf.cz + ((g >> 4) & 3) * SUB)])); last = g
const CACHE := "user://foret.bin"
const LAYOUT := 1                   # à augmenter si ce calcul change
