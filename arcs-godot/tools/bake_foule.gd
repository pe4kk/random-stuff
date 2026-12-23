extends SceneTree
# bake_foule.gd -- dossier : fige le skieur du joueur dans quatre poses (droit, virage à gauche, virage à droite, assis), une pièce par fichier,
# pour que make_foule.py en tire les autres skieurs et les passagers des télésièges.
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]; var b := SkierBody.new(); root.add_child(b); await process_frame
	var parts := {}; var inv := b.m2s.affine_inverse()
	for k in 4:
		var lean: float = [0.0, 0.55, -0.55, 0.0][k]; b.pose([0.42, 0.40, 0.40, 0.0][k], lean, 0.0, 0.0, 0.0, 0.0, 0.0, 1, 0.0)
		if k == 3:      # assis : bassin reculé à hauteur de genou, jambes refaites vers les skis, mains sur les cuisses
			var i: int = b.bi["pelvis"]; var g := b.sk.get_bone_global_pose(i); var par := b.sk.get_bone_parent(i); var pinv := b.sk.get_bone_global_pose(par).affine_inverse() if par >= 0 else Transform3D()
			var want: Vector3 = b.m2s * Vector3(0, b.dims.ankle + 0.075 + b.dims.shin * 0.99, -0.045 - b.dims.thigh * 0.93); var d := want - g.origin
			b.sk.set_bone_pose_position(i, pinv * want); b._set_q("pelvis", g.basis.rotated(b.m2s.basis.x.normalized(), -0.42))
			for s in 2: b._leg(s, b.m2s * b.skis[s].transform, b.m2s.basis.z + b.m2s.basis.y)
			for s in 2: b.poles[s].visible = false
		for mi in b.meshes: _skin(b, mi, inv, parts, k)
		for s in 2:
			for c in b.skis[s].get_children(): _solid(String(c.name) + str(s), c, b.skis[s].transform * c.transform, parts, k)
			_solid("Baton" + str(s), b.poles[s].get_child(0) if b.poles[s].get_child_count() > 0 else b.poles[s], b.poles[s].transform, parts, k)
	for nm in parts:
		var f := FileAccess.open(out + "/" + nm + ".bin", FileAccess.WRITE); var p: Array = parts[nm]; f.store_32(p[0][0].size()); f.store_32(p[4].size()); f.store_buffer(p[4].to_byte_array())
		for k in 4: f.store_buffer(p[k][0].to_byte_array()); f.store_buffer(p[k][1].to_byte_array())
		f.store_buffer(p[5].to_byte_array())
	print("FOULE ", parts.keys()); quit()

func _solid(nm: String, n: Node, t: Transform3D, parts: Dictionary, k: int) -> void:
	var mi := n as MeshInstance3D
	if mi == null: return
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s); var v := PackedVector3Array(); var u := PackedVector3Array()
		for q: Vector3 in a[Mesh.ARRAY_VERTEX]: v.append(t * q)
		for q: Vector3 in a[Mesh.ARRAY_NORMAL]: u.append((t.basis * q).normalized())
		var key := nm + "_" + str(s)
		if k == 0: parts[key] = [[v, u], null, null, null, a[Mesh.ARRAY_INDEX], _col(mi, s, a)]
		else: parts[key][k] = [v, u]

func _skin(b: SkierBody, mi: MeshInstance3D, inv: Transform3D, parts: Dictionary, k: int) -> void:
	if mi.skin == null or String(mi.name).begins_with("Human"): return
	var m := []
	for i in mi.skin.get_bind_count():
		var bn := b.bi.get(mi.skin.get_bind_name(i), mi.skin.get_bind_bone(i)) as int; m.append(inv * b.sk.get_bone_global_pose(bn) * mi.skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s); var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var B: PackedInt32Array = a[Mesh.ARRAY_BONES]; var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var N: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var n := B.size() / V.size(); var v := PackedVector3Array(); var u := PackedVector3Array()
		for i in V.size():
			var p := Vector3.ZERO; var z := Vector3.ZERO; var tw := 0.0
			for q in n:
				var w := W[i * n + q]
				if w > 0.0: p += (m[B[i * n + q]] as Transform3D) * V[i] * w; z += (m[B[i * n + q]] as Transform3D).basis * N[i] * w; tw += w
			v.append(p / maxf(tw, 1e-6)); u.append(z.normalized())
		var key := String(mi.name) + "_" + str(s)
		if k == 0: parts[key] = [[v, u], null, null, null, a[Mesh.ARRAY_INDEX], _col(mi, s, a)]
		else: parts[key][k] = [v, u]

## par sommet : couleur de matière (3), indice de matière dans la pièce (1), place dans le patron (2)
func _col(mi: MeshInstance3D, s: int, a: Array) -> PackedFloat32Array:
	var c := Color(0.5, 0.5, 0.5); var mt := mi.mesh.surface_get_material(s); if mt is BaseMaterial3D: c = (mt as BaseMaterial3D).albedo_color
	var o := PackedFloat32Array(); var kind := {"ecran": 1.0, "ski_dessus": 2.0}.get(mt.resource_name if mt else "", 0.0) as float; var uv = a[Mesh.ARRAY_TEX_UV]; var vc = a[Mesh.ARRAY_COLOR]
	for i in a[Mesh.ARRAY_VERTEX].size():
		var q := c; if vc != null and (vc as PackedColorArray).size() > i: q = c * (vc as PackedColorArray)[i]
		o.append(q.r); o.append(q.g); o.append(q.b); o.append(kind); var w: Vector2 = (uv as PackedVector2Array)[i] if uv != null and (uv as PackedVector2Array).size() > i else Vector2.ZERO; o.append(w.x); o.append(w.y)
	return o
