extends SceneTree
# os du skieur du repos à la position de descente, en repère du modèle (Y haut) : matrices de déformation du maillage
func _initialize() -> void:
	var b := SkierBody.new(); root.add_child(b); await process_frame
	var mi: MeshInstance3D; for m in b.meshes: if String(m.name).begins_with("Veste"): mi = m
	var rest_l := []; for i in b.sk.get_bone_count(): rest_l.append(b.sk.get_bone_pose(i) if b._curl.has(i) else b.sk.get_bone_rest(i))
	b.pose(0.42, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1, 0.0); var pose_l := []; for i in b.sk.get_bone_count(): pose_l.append(b.sk.get_bone_pose(i))
	var out := {"names": [], "steps": [], "skis": []}; var inv := b.m2s.affine_inverse(); var sk := mi.skin
	for k in sk.get_bind_count(): out.names.append(String(sk.get_bind_name(k)))
	for s in 9:
		for i in rest_l.size(): b.sk.set_bone_pose(i, (rest_l[i] as Transform3D).interpolate_with(pose_l[i], s / 8.0))
		var step := []
		for k in sk.get_bind_count():
			var t: Transform3D = inv * b.sk.get_bone_global_pose(b.bi[String(sk.get_bind_name(k))]) * sk.get_bind_pose(k) * mi.transform.affine_inverse() if false else inv * b.sk.get_bone_global_pose(b.bi[String(sk.get_bind_name(k))]) * sk.get_bind_pose(k)
			step.append([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
		out.steps.append(step)
	for s in 2: var t: Transform3D = b.skis[s].transform; out.skis.append([t.origin.x, t.origin.y, t.origin.z])
	print("mesh ", mi.transform, " skis ", out.skis, " bones ", out.names.size()); FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(out)); quit()
