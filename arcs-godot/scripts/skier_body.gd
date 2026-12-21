## Skieur articulé : personnage réaliste MakeHuman (CC0) en tenue de ski (voir tools/make_human.py), animé chaque image par un
## squelette « pilote » calculé depuis la physique (flexion, angulation, schuss, chasse-neige, planté de bâton)
## puis recopié sur les os : visée des membres et IK des jambes vers les chaussures fixées aux skis.
## Repère du skieur : +X gauche, +Y haut, +Z avant (identique à l'espace du squelette importé).
class_name SkierBody
extends Node3D

var sk: Skeleton3D
var mesh: MeshInstance3D
var rest := {}           # nom -> Transform3D de repos (espace squelette)
var bi := {}             # nom -> index d'os
var dims := {}
var skis: Array[Node3D] = []
var poles: Array[Node3D] = []
var cloth: ShaderMaterial
var _curl := {}
var m2s := Transform3D()        # repère du skieur -> espace du squelette
var meshes: Array[MeshInstance3D] = []
var cuffs: Array[Node3D] = []          # colliers des chaussures : suivent le tibia
const ANKLE := Vector3(0, 0.173, -0.045)   # pivot de cheville dans le repère du ski

func _init(jacket := Color(0.72, 0.07, 0.09), pants := Color(0.05, 0.055, 0.07)) -> void:
	var sc: Node3D = load("res://models/human.glb").instantiate()
	add_child(sc)
	sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	for i in sk.get_bone_count():
		bi[sk.get_bone_name(i)] = i
		rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	# passage espace squelette -> repère du modèle : déduit des poses de liaison du skinning
	# (le maillage est recalé par elles ; le squelette importé est décalé d'environ 1 m)
	var t := Transform3D()
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var skin: Skin = mi.skin
		if skin == null: continue
		for k in skin.get_bind_count():
			if skin.get_bind_name(k) == "pelvis":
				var rest_in_mesh := skin.get_bind_pose(k).affine_inverse()
				t = (mi as Node3D).transform * rest_in_mesh * (rest["pelvis"] as Transform3D).affine_inverse()
				break
		if t != Transform3D(): break
	m2s = t.affine_inverse()
	var mat_for := {}
	for nm in ["Veste", "Manches", "Pantalon", "Gants"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/ski_wear.gdshader")
		m.set_shader_parameter("part", {"Veste": 0, "Manches": 0, "Pantalon": 1, "Gants": 2}[nm])
		m.set_shader_parameter("main_color", jacket if nm in ["Veste", "Manches"] else pants)
		m.set_shader_parameter("accent", Color(0.05, 0.06, 0.08) if nm in ["Veste", "Manches"] else pants * 1.5)
		mat_for[nm] = m
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with("Human_") or String(mi.name).begins_with("Human."): mi.visible = false; continue      # yeux, cils et sourcils : derrière le masque
		meshes.append(mi)
		var big := ["Veste", "Manches", "Pantalon", "Casque"].any(func(q): return String(mi.name).begins_with(q))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for nm in mat_for:
			if String(mi.name).begins_with(nm): mi.material_override = mat_for[nm]
	cloth = mat_for["Veste"]
	var P := func(nb: String) -> Vector3: return t * (rest[nb] as Transform3D).origin
	var pelvis: Vector3 = P.call("pelvis")
	var head_j: Vector3 = P.call("head")
	var top := head_j.y + 0.2
	for mi in meshes:
		if String(mi.name) == "Human": top = (mi.transform * mi.get_aabb()).end.y
	dims = {
		"thigh": P.call("calf_l").distance_to(P.call("thigh_l")), "shin": P.call("foot_l").distance_to(P.call("calf_l")),
		"upper": P.call("lowerarm_l").distance_to(P.call("upperarm_l")), "fore": P.call("hand_l").distance_to(P.call("lowerarm_l")),
		"shoulder": P.call("upperarm_l") - pelvis, "head": Vector3(0, (head_j.y + top) / 2.0 + 0.035 - pelvis.y, head_j.z - pelvis.z + 0.01),
		"ankle": P.call("foot_l").y + 0.02, "foot_len": Vector2(P.call("ball_l").x - P.call("foot_l").x, P.call("ball_l").z - P.call("foot_l").z).length(),
		"foot_drop": P.call("foot_l").y - P.call("ball_l").y, "head_r": (top - head_j.y) * 0.86,
	}
	_find_curls()
	_gear()

# ------------------------------------------------------------------ équipement (modélisé par tools/make_outfit.py)
func _gear() -> void:
	var g: Node3D = load("res://models/gear.glb").instantiate()
	var part := func(nm: String) -> MeshInstance3D:
		var o: MeshInstance3D = (g.find_child(nm, true, false) as MeshInstance3D).duplicate()
		o.transform = Transform3D()
		return o
	for s in 2:
		var side := "_r" if s == 0 else "_l"
		var ski := Node3D.new()
		ski.add_child(part.call("Ski"))
		ski.add_child(part.call("Chaussure" + side))
		var cuff: Node3D = part.call("Tige" + side)
		cuff.position = ANKLE
		ski.add_child(cuff); cuffs.append(cuff)
		add_child(ski); skis.append(ski)
		var pole: Node3D = part.call("Baton")
		add_child(pole); poles.append(pole)
	g.free()

# ------------------------------------------------------------------ doigts : poing fermé
func _find_curls() -> void:
	for nm in bi:
		var s: String = nm
		var ok := false
		for f in ["index_0", "middle_0", "ring_0", "pinky_0", "thumb_0"]:
			if s.begins_with(f) and not s.contains("leaf"): ok = true
		if not ok: continue
		var i: int = bi[s]
		var child := -1
		for c in sk.get_bone_children(i): child = c
		if child < 0: continue
		var base := sk.get_bone_rest(i).basis.get_rotation_quaternion()
		var best_axis := Vector3.RIGHT
		var best_y := INF
		for ax in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			sk.set_bone_pose_rotation(i, base * Quaternion(ax, 0.6))
			var y := sk.get_bone_global_pose(child).origin.y
			if y < best_y: best_y = y; best_axis = ax
		sk.set_bone_pose_rotation(i, base)
		var ang := 0.45 if s.begins_with("thumb") else (1.25 if s.contains("_01") else 1.35)
		_curl[i] = base * Quaternion(best_axis, ang)
	for i in _curl: sk.set_bone_pose_rotation(i, _curl[i])

# ------------------------------------------------------------------ pose
static func _frame(dir: Vector3, pole: Vector3) -> Basis:
	var a := dir.normalized()
	var b := pole - a * pole.dot(a)
	if b.length_squared() < 1e-8: b = Vector3(0, 0, 1) - a * a.z
	b = b.normalized()
	return Basis(a, b, a.cross(b))

func _gpose(n: String) -> Transform3D: return sk.get_bone_global_pose(bi[n])

func _set_q(n: String, qd: Basis) -> void:
	var i: int = bi[n]
	var par := sk.get_bone_parent(i)
	var pb := sk.get_bone_global_pose(par).basis if par >= 0 else Basis()
	sk.set_bone_pose_rotation(i, (pb.inverse() * qd).get_rotation_quaternion())

func _aim(n: String, child: String, target: Vector3, rest_pole: Vector3, pole: Vector3) -> void:
	var r: Transform3D = rest[n]
	var rc: Transform3D = rest[child]
	var fr := _frame(rc.origin - r.origin, rest_pole)
	var ft := _frame(target - _gpose(n).origin, pole)
	_set_q(n, ft * fr.inverse() * r.basis)

static func _rx(a: float) -> Basis: return Basis(Vector3.RIGHT, a)
static func _rz(a: float) -> Basis: return Basis(Vector3.BACK, a)

func _knee(hip: Vector3, st: Transform3D, ankle_y: float, lt: float, ls: float, side: float) -> Vector3:
	var dv := st * Vector3(0, ankle_y, -0.045) - hip
	var dist := minf(dv.length(), (lt + ls) * 0.999)
	dv = dv.normalized()
	var kp := st.basis * Vector3.BACK + Vector3(side, 0, 0)
	kp = (kp - dv * kp.dot(dv)).normalized()
	var along := lt * clampf((lt * lt + dist * dist - ls * ls) / (2.0 * lt * dist), -1.0, 1.0)
	return hip + dv * along + kp * sqrt(maxf(0.0, lt * lt - along * along))

func _splay(ski_t: Array, lean: float, ankle_y: float, lt: float, ls: float) -> float:
	var hr := _gpose("thigh_r").origin; var hl := _gpose("thigh_l").origin
	var w := 0.0
	for i in 7:
		if _knee(hl, ski_t[1], ankle_y, lt, ls, -lean * 0.5 + w).x - _knee(hr, ski_t[0], ankle_y, lt, ls, -lean * 0.5 - w).x > 0.19: break
		w += 0.09
	return minf(w, 0.3)

## crouch 0..1, lean (rad), tuck 0..1, t (s), push, brake, plant 0..1, plant_side -1/1, crash 0/1
## vue subjective : tête, casque et veste masqués (la caméra est dedans) ; on garde jambes, gants, bâtons et skis
func set_first_person(on: bool) -> void:
	for p in poles: p.visible = not on
	for mi in meshes:
		for nm in ["Human", "Veste", "Manches", "Gants", "Cagoule", "Casque", "Masque"]:
			if String(mi.name).begins_with(nm): mi.visible = not on

## position des yeux (repère monde)
func eye_position() -> Vector3:
	# articulation de la tête (espace squelette -> repère du skieur), puis yeux un peu au-dessus et devant
	var h := m2s.affine_inverse() * sk.get_bone_global_pose(bi["head"]).origin
	return global_transform * (h + Vector3(0, 0.08, 0.06))

func pose(crouch: float, lean: float, tuck: float, t: float, push: float, brake: float, plant: float, plant_side: int, crash: float, air := 0.0) -> void:
	var a := (0.42 + crouch * 0.6 + tuck * 0.45) * (1.0 - 0.38 * minf(1.0, absf(lean)))      # en virage, la jambe extérieure s'allonge
	var lt: float = dims.thigh
	var ls: float = dims.shin
	var ankle_y: float = dims.ankle + 0.075
	lean = clampf(lean, -0.78, 0.78)
	var lean_t := Transform3D(_rz(lean), Vector3.ZERO)
	var hips_pos := Vector3(-lean * 0.12, ankle_y + (lt + ls) * cos(a) * 0.97, -sin(a) * 0.17)
	var hips_t := lean_t * Transform3D(_rx(a * 0.35), hips_pos)
	# la jambe extérieure ne peut pas s'allonger : le bassin descend jusqu'à ce qu'elle atteigne sa chaussure
	var reach := (lt + ls) * 0.985
	var outer := Vector3(0.13 * signf(lean), ankle_y, -0.045)
	var hip_o := hips_t * Vector3(0.115 * signf(lean), -0.01, 0)
	if absf(lean) > 0.02 and hip_o.distance_to(outer) > reach:
		hips_t.origin += (outer - hip_o) * (1.0 - reach / hip_o.distance_to(outer))
	var torso_t := hips_t * Transform3D(_rx(0.18 + a * 0.12 + tuck * 0.85) * _rz(-lean * 0.55), Vector3.ZERO)
	var hx := -(0.18 + a * 0.42 + tuck * 0.6) * 0.8
	var head_t := torso_t * Transform3D(_rx(hx) * _rz(lean * 0.3), dims.head)
	var plough := brake * 0.28
	var ski_t: Array[Transform3D] = []
	for s in 2:
		var sx := (0.13 + brake * 0.15) * (-1.0 if s == 0 else 1.0)
		var inner := maxf(0.0, -lean if s == 0 else lean)        # ski intérieur : un peu avancé, jambe moins repliée
		# chaque ski pivote sur sa propre carre, au niveau de la neige
		var tr := Transform3D(lean_t.basis * Basis(Vector3.UP, plough if s == 0 else -plough), Vector3(sx, absf(sin(lean)) * 0.035, inner * 0.16))
		if crash > 0.0:             # chute : chaque jambe part de son côté
			var fl := sin(t * 7.0 + s * 2.1)
			tr = Transform3D(tr.basis * _rx(fl * 0.55) * Basis(Vector3.UP, (0.5 if s == 0 else -0.6) + fl * 0.3), tr.origin + Vector3((s * 2 - 1) * 0.12, 0.18 + 0.12 * fl, 0.15 * fl))
		ski_t.append(tr)
		skis[s].transform = tr
	var swing := sin(t * 5.0) * push
	var elbow := []
	var wrist := []
	var upper_b := []
	var lower_b := []
	for s in 2:
		var sg := -1.0 if s == 0 else 1.0
		var pl := sin(minf(1.0, plant) * PI) if plant_side == int(sg) else 0.0
		var ux := -0.72 - tuck * 0.85 + swing * 0.9 - pl * 0.55
		var uz := sg * (0.3 - tuck * 0.18) + sg * 0.44 * air + (sg * sin(t * 11.0 + s) * 0.9 * crash)
		var sh: Vector3 = dims.shoulder
		var up_t := torso_t * Transform3D(_rx(ux) * _rz(uz), Vector3(sg * sh.x, sh.y, sh.z))
		var lo_t := up_t * Transform3D(_rx(-0.8 - tuck * 0.55 + pl * 0.35), Vector3(0, -dims.upper, 0))
		var wr_t := lo_t * Transform3D(_rx(1.3 + tuck * 0.95 - swing * 0.7 - pl * 0.9), Vector3(0, -dims.fore, 0))
		elbow.append(lo_t.origin); wrist.append(wr_t.origin); upper_b.append(up_t.basis); lower_b.append(lo_t.basis)
		poles[s].transform = wr_t * Transform3D(_rz(-sg * 0.12), Vector3.ZERO)
	# ---- recopie sur le squelette (pilote exprimé dans le repère du modèle -> espace squelette)
	hips_t = m2s * hips_t; torso_t = m2s * torso_t; head_t = m2s * head_t
	for s in 2:
		ski_t[s] = m2s * (ski_t[s] as Transform3D)
		elbow[s] = m2s * (elbow[s] as Vector3); wrist[s] = m2s * (wrist[s] as Vector3)
		upper_b[s] = m2s.basis * (upper_b[s] as Basis); lower_b[s] = m2s.basis * (lower_b[s] as Basis)
	var L := func(x: String) -> String: return x + "_l"
	var R := func(x: String) -> String: return x + "_r"
	var p_par := sk.get_bone_parent(bi["pelvis"])
	var pinv := sk.get_bone_global_pose(p_par).affine_inverse() if p_par >= 0 else Transform3D()
	sk.set_bone_pose_position(bi["pelvis"], pinv * hips_t.origin)
	_set_q("pelvis", hips_t.basis * (rest["pelvis"] as Transform3D).basis)
	var qh := hips_t.basis.get_rotation_quaternion()
	var qt := torso_t.basis.get_rotation_quaternion()
	var qhd := head_t.basis.get_rotation_quaternion()
	_set_q("spine_01", Basis(qh.slerp(qt, 0.4)) * (rest["spine_01"] as Transform3D).basis)
	_set_q("spine_02", Basis(qh.slerp(qt, 0.75)) * (rest["spine_02"] as Transform3D).basis)
	_set_q("spine_03", Basis(qt) * (rest["spine_03"] as Transform3D).basis)
	_set_q("neck_01", Basis(qt.slerp(qhd, 0.5)) * (rest["neck_01"] as Transform3D).basis)
	_set_q("head", Basis(qhd) * (rest["head"] as Transform3D).basis)
	for s in 2:
		var side: Callable = L if s == 1 else R          # bras 1 = gauche (+X)
		_aim(side.call("upperarm"), side.call("lowerarm"), elbow[s], Vector3.FORWARD, (upper_b[s] as Basis) * Vector3.FORWARD)
		_aim(side.call("lowerarm"), side.call("hand"), wrist[s], Vector3.BACK, (lower_b[s] as Basis) * Vector3.BACK)
	# jambes : IK à deux os vers la chaussure ; les genoux gardent 19 cm d'écart
	var splay := _splay(ski_t, lean, ankle_y, lt, ls)
	for s in 2:
		var side: Callable = L if s == 1 else R
		var st: Transform3D = ski_t[s]
		var fwd := st.basis * Vector3.BACK
		var upv := st.basis * Vector3.UP
		var ankle := st * Vector3(0, ankle_y, -0.045)
		var hip := _gpose(side.call("thigh")).origin
		var dv := ankle - hip
		var dist := minf(dv.length(), (lt + ls) * 0.999)
		dv = dv.normalized()
		var kp := fwd + Vector3(1, 0, 0) * (-lean * 0.5 + (splay if s == 1 else -splay))
		kp = (kp - dv * kp.dot(dv)).normalized()
		var ca := (lt * lt + dist * dist - ls * ls) / (2.0 * lt * dist)
		var along := lt * clampf(ca, -1.0, 1.0)
		var hgt := sqrt(maxf(0.0, lt * lt - along * along))
		var knee := hip + dv * along + kp * hgt
		var ankle_t := hip + dv * dist
		_aim(side.call("thigh"), side.call("calf"), knee, Vector3.BACK, kp)
		_aim(side.call("calf"), side.call("foot"), ankle_t, Vector3.BACK, kp)
		# le collier de la chaussure suit le tibia (genou avancé, flexion de cheville)
		var kd := (st.affine_inverse() * knee - ANKLE).normalized()
		cuffs[s].basis = _frame(kd, Vector3.BACK) * _frame(Vector3.UP, Vector3.BACK).inverse()
		_aim(side.call("foot"), side.call("ball"), ankle_t + fwd * dims.foot_len - upv * dims.foot_drop, Vector3.UP, upv)
