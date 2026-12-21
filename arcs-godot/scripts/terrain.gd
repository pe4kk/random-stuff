## Terrain en anneaux concentriques (clipmap) : chaque niveau double la taille de maille,
## centré sur la caméra ; le relief est lu dans le shader. Détail constant à l'écran, coût fixe.
class_name Terrain
extends Node3D

const LEVELS := 10
const N := 192            # mailles par côté et par niveau
const BASE := 1.0         # taille de maille du niveau 0 (m)

var material: ShaderMaterial
const Q := N / 4          # côté d'un bloc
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
				blocks.append([mi, r])
		rings.append(blocks)
		_last.append(Vector2(INF, INF))

## bloc de mailles unitaires
func _block(r: Rect2i) -> ArrayMesh:
	if _cache.has(r): return _cache[r]
	var w := r.size.x + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(r.position.y, r.end.y + 1):
		for i in range(r.position.x, r.end.x + 1): verts.append(Vector3(i, 0, j))
	for j in r.size.y:
		for i in r.size.x:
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

## boîte englobante d'un bloc : altitudes sondées sur 5 × 5 points, avec une marge selon la taille du bloc
func _bounds(r: Rect2i, s: float, c: Vector2) -> AABB:
	var lo := INF
	var hi := -INF
	var size := Vector2(r.size) * s
	for j in 5:
		for i in 5:
			var p := c + Vector2(r.position) * s + size * Vector2(i, j) / 4.0
			var h: float
			if _h[0].inside(p.x, p.y, 150.0): h = _h[0].height(p.x, p.y)
			elif _h[1].inside(p.x, p.y, 1000.0): h = _h[1].height(p.x, p.y)
			else: h = _h[2].height(p.x, p.y)
			lo = minf(lo, h); hi = maxf(hi, h)
	var pad := minf(size.x * 0.22 + 4.0, 900.0)
	return AABB(Vector3(r.position.x * s, lo - pad - (400.0 if s > 100.0 else 0.0), r.position.y * s), Vector3(size.x, hi - lo + 2.0 * pad + (400.0 if s > 100.0 else 0.0), size.y)).grow(s * 2.0)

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
		var me := c != _last[l]
		if me or moved:
			for b in rings[l]:
				var mi: MeshInstance3D = b[0]
				if me:
					mi.position = Vector3(c.x, 0.0, c.y)
					mi.custom_aabb = _bounds(b[1], s, c)
					mi.set_instance_shader_parameter("level_info", Vector4(s, e, 0, 0))
				mi.set_instance_shader_parameter("inner_info", Vector4(prev_c.x, prev_c.y, prev_e, 0))
		_last[l] = c
		moved = me
		prev_c = c
		prev_e = e
