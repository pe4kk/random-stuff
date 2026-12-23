## Sillage en poudreuse : deux lèvres de neige cassées de chaque côté du sillon, et le bourrelet que poussent les tibias.
## Morceaux de 32 sections (10 m), à la place réservée d'avance : un pas n'envoie que la nouvelle section.
class_name Wake
extends Node3D

const STEP := 0.32
const PART := 32
const KEEP := 40
var _mat: ShaderMaterial
var _core: HeightField
var _parts: Array[MeshInstance3D] = []
var _box := AABB()
var _n := 0
var _prev := []      # section précédente : 6 points
var _last := Vector3(0, -1e6, 0)
var _mound: MeshInstance3D
var _mound_mat: ShaderMaterial
var _flow := 0.0
var _size := 0.0

func _init(core: HeightField, sun_core: Texture2D) -> void:
	_core = core
	_mat = ShaderMaterial.new(); _mat.shader = load("res://shaders/neige.gdshader"); _mat.set_shader_parameter("sun_core", sun_core)
	_mound_mat = _mat.duplicate(); _mound_mat.set_shader_parameter("wave", 1.0)
	_mound = MeshInstance3D.new(); _mound.mesh = _dome(); _mound.material_override = _mound_mat; _mound.visible = false
	_mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_mound)
	_part()

## le bourrelet : bombé, creusé là où passent les jambes, plus haut devant et sur les côtés ; hauteur 1, mis à l'échelle ensuite
func _dome() -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 7; var g := []; var nx := 11; var nz := 13
	for j in nz + 1:
		for i in nx + 1:
			var x := lerpf(-1.0, 1.0, i / float(nx)); var z := lerpf(-1.0, 1.0, j / float(nz)); var inner := i > 0 and i < nx and j > 0 and j < nz
			if inner: x += r.randf_range(-0.07, 0.07); z += r.randf_range(-0.07, 0.07)
			var d := sqrt(x * x + z * z); var h := pow(clampf(1.0 - d * d, 0.0, 1.0), 0.8) * (0.62 + 0.55 * smoothstep(0.15, 0.5, absf(x)) + 0.25 * z)
			g.append(Vector3(x * 0.56, h * r.randf_range(0.8, 1.2) - 0.06, z * 0.75 - 0.05) if d < 1.0 else Vector3(x * 0.56 / d, -0.6, z * 0.75 / d - 0.05))
	var v := PackedVector3Array()
	for j in nz:
		for i in nx:
			var a: int = j * (nx + 1) + i; var q := [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1] if (i + j) % 2 == 0 else [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]
			for k: int in q: v.append(g[k])
	return _mesh(v)

func _mesh(v: PackedVector3Array) -> ArrayMesh:
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

func _part() -> void:
	var p: MeshInstance3D; var v := PackedVector3Array(); v.resize(PART * 24); _n = 0; _box = AABB()
	if _parts.size() >= KEEP: p = _parts.pop_front(); (p.mesh as ArrayMesh).surface_update_vertex_region(0, 0, v.to_byte_array())      # le plus ancien resservira
	else: p = MeshInstance3D.new(); p.mesh = _mesh(v); p.material_override = _mat; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; p.visibility_range_end = 220.0; add_child(p)
	p.visible = false; _parts.append(p)

func cut() -> void:
	_prev = []; _last = Vector3(0, -1e6, 0)

## p : milieu des skis ; side : vecteur latéral ; deep : profondeur 0..1 ; turn : appui 0..1 ; out : côté où part la neige
func trace(p: Vector3, side: Vector3, deep: float, turn: float, out: float) -> void:
	if deep < 0.12: cut(); return
	if _last.y > -1e5:
		var d := Vector2(p.x - _last.x, p.z - _last.z).length()
		if d < STEP: return
		if d > 6.0: cut()
	side = Vector3(side.x, 0, side.z).normalized(); var fwd := side.cross(Vector3.UP); var s := []
	for k: float in [-1.0, 1.0]:
		var big := deep * (0.06 + 0.13 * turn * maxf(0.0, k * out) + 0.03 * turn) * (1.0 if not _prev.is_empty() else 0.0)
		var h := big * (randf_range(0.7, 1.7) if randf() < 0.6 else randf_range(0.1, 0.5)); var w := 0.33 + 0.10 * turn
		for q: Vector2 in [Vector2(w, 0.012), Vector2(w + randf_range(0.03, 0.12), h), Vector2(w + 0.15 + big * 1.2 + randf_range(-0.04, 0.12), -0.05)]:
			var o := p + side * k * q.x + fwd * randf_range(-0.09, 0.09); o.y = _core.height(o.x, o.z) + q.y; s.append(o)
	if not _prev.is_empty():
		var v := PackedVector3Array(); var part := _parts[-1]
		for k: int in [0, 1, 3, 4]:
			for t: Vector3 in [_prev[k], _prev[k + 1], s[k], _prev[k + 1], s[k + 1], s[k]]: v.append(t)
		if _n == 0: _box = AABB(v[0], Vector3.ZERO)
		for t in v: _box = _box.expand(t)
		(part.mesh as ArrayMesh).surface_update_vertex_region(0, _n * 288, v.to_byte_array()); part.custom_aabb = _box; part.visible = true; _n += 1
		if _n >= PART: _part()
	_prev = s; _last = p

## à chaque image : le bourrelet suit les skis
func push(at: Vector3, fwd: Vector3, deep: float, speed: float, turn: float, out: float, dt: float) -> void:
	_flow += speed * dt; _size = lerpf(_size, deep * smoothstep(1.5, 9.0, speed) * (0.75 + 0.6 * turn), minf(1.0, dt * 9.0))
	_mound.visible = _size > 0.04
	if not _mound.visible: return
	var n := _core.normal(at.x, at.z); var x := fwd.cross(n).normalized() * -1.0; var z := x.cross(n).normalized(); at.y = _core.height(at.x, at.z)
	_mound.global_transform = Transform3D(Basis(x * (0.8 + 0.3 * _size), n * 0.21 * _size, z * (0.9 + 0.25 * _size)), at + x * out * 0.12 * turn)
	_mound_mat.set_shader_parameter("flow", _flow)
