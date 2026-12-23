## Traces de skis creusées : rubans continus par paquets de 256 segments. Chaque paquet a sa place réservée dès le départ :
## un ajout n'envoie que le nouveau segment. Éclairées selon le soleil dans le shader.
class_name Tracks
extends Node3D

const BATCH := 256
var max_batches := 60
var material: ShaderMaterial
var _batches: Array[MeshInstance3D] = []
var _cur: MeshInstance3D
var _box := AABB()
var _n := 0
var _last := {}      # clé -> dernier point
var _edge := {}      # clé -> [gauche, droite] du segment précédent
var min_step := 0.3

func _init(sun_dir: Vector3) -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/tracks.gdshader")
	material.set_shader_parameter("sun_dir", sun_dir.normalized())
	_new_batch()

func _new_batch() -> void:
	_n = 0; _box = AABB()
	if _batches.size() >= max_batches:      # le plus ancien paquet resservira : vidé, puis rempli à nouveau
		_cur = _batches.pop_front(); var zero := PackedByteArray(); zero.resize(BATCH * 72 + 72); (_cur.mesh as ArrayMesh).surface_update_vertex_region(0, 0, zero)
	else:
		var arr := []; arr.resize(Mesh.ARRAY_MAX); var p := PackedVector3Array(); var u := PackedVector2Array(); p.resize(BATCH * 6 + 6); u.resize(BATCH * 6 + 6)
		arr[Mesh.ARRAY_VERTEX] = p; arr[Mesh.ARRAY_TEX_UV] = u; arr[Mesh.ARRAY_TEX_UV2] = u; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_cur = MeshInstance3D.new(); _cur.mesh = m; _cur.material_override = material; _cur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_cur)
	_cur.visible = false; _batches.append(_cur)

func reset(key := 0) -> void:
	_last.erase(key * 2); _last.erase(key * 2 + 1); _edge.erase(key * 2); _edge.erase(key * 2 + 1)

## points : un point par ski ; side : vecteur latéral horizontal ; width en m ; strength 0..1
func add(points: Array, side: Vector3, width: float, strength: float, key := 0) -> void:
	var first := _n; var pos := PackedVector3Array(); var uv := PackedFloat32Array()
	side = Vector3(side.x, 0, side.z).normalized()
	for s in points.size():
		var slot: int = key * 2 + s
		var p: Vector3 = points[s] + Vector3(0, 0.03, 0)
		if not _last.has(slot):
			_last[slot] = p; _edge.erase(slot); continue
		var prev: Vector3 = _last[slot]
		var d2 := prev.distance_squared_to(p)
		if d2 < min_step * min_step: continue
		if d2 > 36.0:
			_last[slot] = p; _edge.erase(slot); continue
		var w := width * 0.5
		var a: Vector3; var b: Vector3
		if _edge.has(slot):
			a = _edge[slot][0]; b = _edge[slot][1]
		else:
			a = prev - side * w; b = prev + side * w
		var c := p - side * w
		var e := p + side * w
		for q in [[a, -1.0], [b, 1.0], [c, -1.0], [b, 1.0], [e, 1.0], [c, -1.0]]:
			pos.append(q[0]); uv.append(q[1]); uv.append(strength); uv.append(side.x); uv.append(side.z)
		_edge[slot] = [c, e]
		_last[slot] = p
		_n += 1
	if _n > first:      # par segment : 6 sommets de 12 octets, et 6 fois 16 octets de coordonnées
		var m := _cur.mesh as ArrayMesh; m.surface_update_vertex_region(0, first * 72, pos.to_byte_array()); m.surface_update_attribute_region(0, first * 96, uv.to_byte_array())
		if first == 0: _box = AABB(pos[0], Vector3.ZERO)
		for q in pos: _box = _box.expand(q)
		_cur.custom_aabb = _box; _cur.visible = true
		if _n >= BATCH: _new_batch()
