extends SceneTree
# bake_mains.gd : tire du skieur ses deux mains gantées, ses manches et ses bâtons pour la vue « dans les yeux du skieur » -> models/main_g.res et main_d.res
# repère : origine au creux du poing, +Z devant, +X à gauche, bâton presque debout. À relancer après un changement de models/human.glb :
#   godot --headless --path . -s tools/bake_mains.gd
func _initialize() -> void:
	var b := SkierBody.new(); root.add_child(b); await process_frame
	b.pose(0.42, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1, 0.0)
	var inv := b.m2s.affine_inverse()
	for s in 2:
		var e := "_l" if b.poles[s].transform.origin.x > 0.0 else "_r"
		var up: Vector3 = b.poles[s].transform.basis.y.normalized()
		var wrist: Vector3 = inv * b.sk.get_bone_global_pose(b.bi["hand" + e]).origin; var elbow: Vector3 = inv * b.sk.get_bone_global_pose(b.bi["lowerarm" + e]).origin
		var a := elbow - wrist; var z := -(a - up * a.dot(up)).normalized(); var x := up.cross(z).normalized()
		var fr := Basis(Vector3.RIGHT, 0.285) * Basis(x, up, z).inverse()
		var out := ArrayMesh.new(); var o: Vector3 = b.poles[s].transform.origin
		for nm in ["Gants", "Veste"]:
			for mi in b.meshes:
				if not String(mi.name).begins_with(nm): continue
				var arr := _part(b, mi, inv, e, nm == "Gants")
				_place(arr, fr, o); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var solids := b.poles[s].find_children("*", "MeshInstance3D", true, false)
		if b.poles[s] is MeshInstance3D: solids.push_front(b.poles[s])
		for q in solids:
			for f in (q as MeshInstance3D).mesh.get_surface_count():
				var arr: Array = q.mesh.surface_get_arrays(f); var t: Transform3D = b.global_transform.affine_inverse() * q.global_transform
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in vs.size(): vs[i] = t * vs[i]; ns[i] = (t.basis * ns[i]).normalized()
				arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns; arr[Mesh.ARRAY_TANGENT] = null
				_place(arr, fr, o); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var p := "res://models/main_%s.res" % ("g" if e == "_l" else "d"); print("MAIN ", p, " ", s, " surfaces ", out.get_surface_count(), " ", out.get_aabb(), " err ", ResourceSaver.save(out, p, ResourceSaver.FLAG_COMPRESS))
	quit()

# les pièces d'un vêtement (une par matière) réunies en une seule
func _all(m: Mesh) -> Array:
	var A: Array = m.surface_get_arrays(0)
	for f in range(1, m.get_surface_count()):
		var B: Array = m.surface_get_arrays(f); var n: int = A[Mesh.ARRAY_VERTEX].size()
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if A[k] != null and B[k] != null: var q = A[k]; q.append_array(B[k]); A[k] = q
		var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]; for i in B[Mesh.ARRAY_INDEX]: I.append(i + n)
		A[Mesh.ARRAY_INDEX] = I
	return A

func _place(arr: Array, fr: Basis, o: Vector3) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in vs.size(): vs[i] = fr * (vs[i] - o); ns[i] = fr * ns[i]
	arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns
	if arr[Mesh.ARRAY_TANGENT] != null:
		var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		for i in vs.size(): var t := fr * Vector3(ts[i * 4], ts[i * 4 + 1], ts[i * 4 + 2]); ts[i * 4] = t.x; ts[i * 4 + 1] = t.y; ts[i * 4 + 2] = t.z
		arr[Mesh.ARRAY_TANGENT] = ts

# triangles d'une pièce qui suivent surtout le bras « e », déformés comme à l'écran
func _part(b: SkierBody, mi: MeshInstance3D, inv: Transform3D, e: String, glove: bool) -> Array:
	var A := _all(mi.mesh); var skin := mi.skin; var M: Array[Transform3D] = []; var arm := PackedByteArray()
	for k in skin.get_bind_count():
		var nm := String(skin.get_bind_name(k)); if nm == "": nm = b.sk.get_bone_name(skin.get_bind_bone(k))
		M.append(inv * b.sk.get_bone_global_pose(b.bi[nm]) * skin.get_bind_pose(k)); arm.append(1 if nm.ends_with(e) and (glove or nm.begins_with("lowerarm") or nm.begins_with("upperarm") or nm.begins_with("hand")) else 0)
	var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var N: PackedVector3Array = A[Mesh.ARRAY_NORMAL]; var T: PackedFloat32Array = A[Mesh.ARRAY_TANGENT] if A[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var U: PackedVector2Array = A[Mesh.ARRAY_TEX_UV]; var C = A[Mesh.ARRAY_COLOR]; var B: PackedInt32Array = A[Mesh.ARRAY_BONES]; var W: PackedFloat32Array = A[Mesh.ARRAY_WEIGHTS]; var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]
	var q := B.size() / V.size(); var keep := PackedInt32Array(); keep.resize(V.size()); keep.fill(-1)
	var v2 := PackedVector3Array(); var n2 := PackedVector3Array(); var t2 := PackedFloat32Array(); var u2 := PackedVector2Array(); var c2 := PackedColorArray(); var i2 := PackedInt32Array()
	for i in V.size():
		var own := 0.0; var p := Vector3.ZERO; var n := Vector3.ZERO; var t := Vector3.ZERO
		for j in q: own += W[i * q + j] * arm[B[i * q + j]]
		if own < 0.6: continue
		for j in q:
			var w := W[i * q + j]
			if w <= 0.0: continue
			var m := M[B[i * q + j]]; p += m * V[i] * w; n += m.basis * N[i] * w
			if T.size() > 0: t += m.basis * Vector3(T[i * 4], T[i * 4 + 1], T[i * 4 + 2]) * w
		keep[i] = v2.size(); v2.append(p); n2.append(n.normalized()); u2.append(U[i] if U.size() > 0 else Vector2.ZERO); c2.append(C[i] if C != null else Color.WHITE)
		if T.size() > 0: t = t.normalized(); t2.append_array([t.x, t.y, t.z, T[i * 4 + 3]])
	for f in range(0, I.size(), 3):
		if keep[I[f]] >= 0 and keep[I[f + 1]] >= 0 and keep[I[f + 2]] >= 0: i2.append_array([keep[I[f]], keep[I[f + 1]], keep[I[f + 2]]])
	var r := []; r.resize(Mesh.ARRAY_MAX); r[Mesh.ARRAY_VERTEX] = v2; r[Mesh.ARRAY_NORMAL] = n2; r[Mesh.ARRAY_TEX_UV] = u2; r[Mesh.ARRAY_COLOR] = c2; r[Mesh.ARRAY_INDEX] = i2
	if t2.size() > 0: r[Mesh.ARRAY_TANGENT] = t2
	return r
