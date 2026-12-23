## Terrain en anneaux concentriques (clipmap) : chaque niveau double la taille de maille,
## centré sur la caméra ; le relief est lu dans le shader. Détail constant à l'écran, coût fixe.
class_name Terrain
extends Node3D

const LEVELS := 10
const N := 192            # mailles par côté et par niveau
const BASE := 1.0         # taille de maille du niveau 0 (m)

var material: ShaderMaterial
const Q := N / 4          # côté d'un bloc
const STRIP := 8
var rings: Array = []     # par niveau : [[MeshInstance3D, Rect2i], …]
var _last: Array[Vector2] = []
var _cache := {}
var _h: Array = []

func _init(core: HeightField, mid: HeightField, far: HeightField, tex: Dictionary) -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("core_h", core.texture)
	material.set_shader_parameter("mid_h", mid.texture)
	material.set_shader_parameter("far_h", far.texture)
	material.set_shader_parameter("core_half", core.half)
	material.set_shader_parameter("mid_half", mid.half)
	material.set_shader_parameter("far_half", far.half)
	for k in tex: material.set_shader_parameter(k, tex[k])
	_h = [core, mid, far]
	# chaque anneau = 4 × 4 blocs (les 4 du centre retirés : couverts par le niveau plus fin), éliminés hors champ un par un
	for l in LEVELS:
		var blocks := []
		for bj in 4:
			for bi in 4:
				var inner := bi in [1, 2] and bj in [1, 2]
				if l > 0 and inner: continue
				var r := Rect2i(bi * Q - N / 2, bj * Q - N / 2, Q, Q)
				if l > 0:
					# les blocs voisins du trou débordent de 3 mailles : l'anneau fin est recalé par pas de 2
					if bj in [1, 2]: r = r.grow_side(SIDE_RIGHT, 3) if bi == 0 else r.grow_side(SIDE_LEFT, 3)
					elif bi in [1, 2]: r = r.grow_side(SIDE_BOTTOM, 3) if bj == 0 else r.grow_side(SIDE_TOP, 3)
				var mi := MeshInstance3D.new()
				mi.mesh = _block(r); mi.material_override = material
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 4 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				blocks.append([mi, r, Rect2i(), Vector2.ZERO])
		rings.append(blocks); _tiles.append({})
		_last.append(Vector2(INF, INF))

## bloc de mailles unitaires
func _block(r: Rect2i) -> ArrayMesh:
	if _cache.has(r): return _cache[r]
	var w := r.size.x + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(r.position.y, r.end.y + 1):
		for i in range(r.position.x, r.end.x + 1): verts.append(Vector3(i, 0, j))
	for i0 in range(0, r.size.x, STRIP):      # par bandes étroites : la carte garde les sommets de la rangée précédente en mémoire
		for j in r.size.y:
			for i in range(i0, mini(i0 + STRIP, r.size.x)):
				var a := j * w + i
				idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array(); normals.resize(verts.size()); normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = normals
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cache[r] = m
	return m

## altitudes extrêmes d'un carreau d'un demi-bloc (3 × 3 sondages), gardées en mémoire : se recentrer ne resonde que les carreaux nouveaux
var _tiles: Array[Dictionary] = []
func _tile(l: int, k: Vector2i, t: float) -> Vector2:
	var d: Dictionary = _tiles[l]
	var v = d.get(k)
	if v != null: return v
	var lo := INF; var hi := -INF
	for j in 3:
		for i in 3:
			var x := (k.x + i * 0.5) * t; var z := (k.y + j * 0.5) * t; var h: float
			if _h[0].inside(x, z, 38.0): h = _h[0].height(x, z)
			elif _h[1].inside(x, z, 1000.0): h = _h[1].height(x, z)
			else: h = _h[2].height(x, z)
			lo = minf(lo, h); hi = maxf(hi, h)
	if d.size() > 4000: d.clear()
	d[k] = Vector2(lo, hi)
	return d[k]

## boîte englobante d'un bloc, avec une marge selon sa taille
func _bounds(l: int, b: Array, s: float, c: Vector2) -> AABB:
	var r: Rect2i = b[1]; var t := s * Q / 2.0
	var x0 := c.x + r.position.x * s; var z0 := c.y + r.position.y * s; var size := Vector2(r.size) * s
	var i0 := floori(x0 / t); var j0 := floori(z0 / t); var span := Rect2i(i0, j0, ceili((x0 + size.x) / t) - i0, ceili((z0 + size.y) / t) - j0)
	if span != b[2]:                      # mêmes carreaux qu'au recentrage précédent : mêmes altitudes
		var a := INF; var z := -INF
		for j in range(span.position.y, span.end.y):
			for i in range(span.position.x, span.end.x):
				var v := _tile(l, Vector2i(i, j), t)
				a = minf(a, v.x); z = maxf(z, v.y)
		b[2] = span; b[3] = Vector2(a, z)
	var lo: float = b[3].x; var hi: float = b[3].y
	var pad := minf(size.x * 0.22 + 4.0, 900.0); var deep := 400.0 if s > 100.0 else 0.0
	return AABB(Vector3(r.position.x * s, lo - pad - deep, r.position.y * s), Vector3(size.x, hi - lo + 2.0 * pad + deep, size.y)).grow(s * 2.0)

## recentre les anneaux sur la caméra (alignés sur la maille double de chaque niveau)
func update(cam: Vector3) -> void:
	var prev_c := Vector2.ZERO
	var prev_e := 0.0
	var moved := false
	for l in LEVELS:
		var s := BASE * pow(2.0, l)
		var snap := 2.0 * s
		var c := Vector2(floorf(cam.x / snap + 0.5) * snap, floorf(cam.z / snap + 0.5) * snap)
		var e := N * s * 0.5
		var me := c != _last[l]; var first := _last[l].x == INF
		if me or moved:
			for b in rings[l]:
				var mi: MeshInstance3D = b[0]
				if me:
					mi.position = Vector3(c.x, 0.0, c.y)
					mi.custom_aabb = _bounds(l, b, s, c)
					if first: mi.set_instance_shader_parameter("level_info", Vector4(s, e, 0, 0))
				mi.set_instance_shader_parameter("inner_info", Vector4(prev_c.x, prev_c.y, prev_e, 0))
		_last[l] = c
		moved = me
		prev_c = c
		prev_e = e
