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
var _curl := {}
var _fist := {}
var m2s := Transform3D()        # repère du skieur -> espace du squelette
var meshes: Array[MeshInstance3D] = []
var cuffs: Array[Node3D] = []          # colliers des chaussures : suivent le tibia
const ANKLE := Vector3(0, 0.173, -0.045)   # pivot de cheville dans le repère du ski

## tenues débloquées avec les étoiles : [veste, pantalon, bandes]
const WEAR := [[Color(0.108, 0.113, 0.128), Color(0.100, 0.105, 0.119), Color(0.066, 0.069, 0.080)], [Color(0.72, 0.07, 0.09), Color(0.05, 0.055, 0.07), Color(0.05, 0.06, 0.08)], [Color(0.045, 0.07, 0.20), Color(0.045, 0.05, 0.07), Color(0.80, 0.42, 0.05)], [Color(0.03, 0.22, 0.13), Color(0.20, 0.15, 0.10), Color(0.75, 0.66, 0.45)],
	[Color(0.85, 0.62, 0.04), Color(0.06, 0.07, 0.10), Color(0.06, 0.07, 0.10)], [Color(0.42, 0.68, 0.82), Color(0.70, 0.75, 0.80), Color(0.03, 0.14, 0.36)], [Color(0.85, 0.24, 0.03), Color(0.24, 0.03, 0.05), Color(0.95, 0.68, 0.10)], [Color(0.80, 0.50, 0.10), Color(0.06, 0.05, 0.05), Color(0.97, 0.86, 0.55)]]
var _wear := {}
func wear(i: int) -> void:
	for nm in _wear:
		if nm in ["Gants", "Cagoule"]: continue
		var up: bool = nm != "Pantalon" and nm != "Sac"
		_wear[nm].set_shader_parameter("main_color", WEAR[i][0 if up else 1]); _wear[nm].set_shader_parameter("accent", WEAR[i][2] if up or i == 0 else (WEAR[i][1] as Color) * 1.5)

## sac à dos : avec lui, la capuche retombe par-dessus
var bag := true
func set_bag(on: bool) -> void: bag = on; _show()

## verre du masque : [reflet de face, reflet sur les bords]
const LENS := [["Or", Color(1.0, 0.66, 0.20), Color(1.0, 0.24, 0.05)], ["Argent", Color(0.86, 0.90, 0.96), Color(0.42, 0.52, 0.70)], ["Bleu glacier", Color(0.30, 0.78, 1.0), Color(0.16, 0.20, 0.95)], ["Noir", Color(0.13, 0.13, 0.15), Color(0.05, 0.05, 0.07)]]
var _lens := ShaderMaterial.new()
func lens(i: int) -> void: _lens.set_shader_parameter("face", LENS[i][1]); _lens.set_shader_parameter("bord", LENS[i][2])

## poudre accrochée au tissu (0..1) et vent (0..1), réglés à chaque image par main.gd
func weather(snow: float, wind: float) -> void:
	for nm in _wear: _wear[nm].set_shader_parameter("neige", snow); _wear[nm].set_shader_parameter("vent", wind)

## mains de la vue subjective : mêmes tissus que le skieur, ils changent avec la tenue
func dress_hand(h: MeshInstance3D) -> void:
	h.set_surface_override_material(0, _wear["Gants"]); h.set_surface_override_material(1, _wear["Veste"])
	var q := poles[0].find_children("*", "MeshInstance3D", true, false); if poles[0] is MeshInstance3D: q.push_front(poles[0])
	var i := 2
	for m in q:
		for f in m.mesh.get_surface_count():
			if i < h.mesh.get_surface_count(): h.set_surface_override_material(i, m.get_active_material(f)); i += 1

func _init() -> void:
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
	for nm in ["Veste", "Col", "Capuche", "Pantalon", "Gants", "Cagoule", "Sac"]:
		var m := ShaderMaterial.new(); var part: int = {"Veste": 0, "Col": 0, "Capuche": 3, "Pantalon": 1, "Gants": 2, "Cagoule": 4, "Sac": 5}[nm]
		m.shader = load("res://shaders/ski_wear.gdshader"); m.set_shader_parameter("part", part)
		if part < 2: var tx := "res://models/tenue_%s_" % ("pantalon" if part == 1 else "veste"); m.set_shader_parameter("relief", load(tx + "relief.png")); m.set_shader_parameter("matiere", load(tx + "matiere.png"))
		if part == 2 or part == 4: m.set_shader_parameter("main_color", Color(0.088, 0.091, 0.102)); m.set_shader_parameter("accent", Color(0.088, 0.091, 0.102))
		mat_for[nm] = m
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		meshes.append(mi)
		var big := ["Veste", "Capuche", "Pantalon", "Casque", "Sac"].any(func(q): return String(mi.name).begins_with(q))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for nm in mat_for:
			if String(mi.name).begins_with(nm): mi.material_override = mat_for[nm]
	_wear = mat_for; wear(0); _lens.shader = load("res://shaders/masque.gdshader"); lens(0); _show()
	for mi in meshes:
		if String(mi.name).begins_with("Masque"):
			for f in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_material(f).resource_name == "ecran": mi.set_surface_override_material(f, _lens)
	var P := func(nb: String) -> Vector3: return t * (rest[nb] as Transform3D).origin
	var pelvis: Vector3 = P.call("pelvis")
	var head_j: Vector3 = P.call("head")
	var top := head_j.y + 0.154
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

## crouch 0..1, lean (rad), tuck 0..1, t (s), push, brake, plant 0..1, plant_side -1/1, wobble 0..1 (bras écartés pour se rattraper)
## vue subjective : tête, casque et veste masqués (la caméra est dedans) ; on garde jambes, gants, bâtons et skis
var _fp := false
func set_first_person(on: bool) -> void:
	if on == _fp: return
	_fp = on; for p in poles: p.visible = not on
	_show()

func _show() -> void:
	for mi in meshes:
		var nm := String(mi.name); mi.visible = nm.begins_with("Pantalon") or not _fp
		if nm == "Sac" or nm == "Capuchesac": mi.visible = mi.visible and bag
		if nm == "Capuche": mi.visible = mi.visible and not bag

## position des yeux (repère monde)
func eye_position() -> Vector3:
	# articulation de la tête (espace squelette -> repère du skieur), puis yeux un peu au-dessus et devant
	var h := m2s.affine_inverse() * sk.get_bone_global_pose(bi["head"]).origin
	return global_transform * (h + Vector3(0, 0.08, 0.06))

# figures en l'air, réglées par main.gd avant pose()
var tr_spin := 0.0                  # rotation en cours, -1..1 (+ vers la gauche)
var tr_arch := 0.0                  # corps cambré, bras lancés vers le haut (départ d'un backflip)
var tr_tuck := 0.0                  # groupé
var tr_open := 0.0                  # ouvert, bras écartés : il voit la neige arriver
var tr_grab := 0.0
var tr_kind := 0
var com := 0.95                     # hauteur du centre du corps dans la pose
# par grab : pli du buste, roulis, lacet ; puis par ski (droit, gauche) : décalage, tangage (+ spatule en bas), lacet, roulis ; main(s) et point tenu sur le ski
const GRAB := [
	{"fold": 0.45, "roll": 0.42, "yaw": -0.10, "ski": [[Vector3(0.03, 0.36, 0.02), -0.12, 0.22, -0.42], [Vector3(0.05, 0.27, 0.04), -0.02, 0.22, -0.30]], "hand": [[0, 0, Vector3(-0.075, 0.05, -0.02)]]},
	{"fold": 0.62, "roll": 0.10, "yaw": -0.60, "ski": [[Vector3(0.06, 0.40, 0.06), -0.34, 0.34, -0.20], [Vector3(-0.03, 0.27, 0.0), 0.04, -0.26, 0.10]], "hand": [[1, 0, Vector3(-0.02, 0.05, 0.30)]]},
	{"fold": -0.10, "roll": 0.18, "yaw": -0.62, "ski": [[Vector3(-0.02, 0.44, -0.20), 1.02, 0.0, -0.10], [Vector3(0.02, 0.16, 0.14), -0.16, 0.05, 0.0]], "hand": [[0, 0, Vector3(-0.02, 0.05, -0.56)]]},
	{"fold": 0.80, "roll": 0.0, "yaw": 0.0, "ski": [[Vector3(-0.02, 0.36, 0.40), -0.98, 0.0, 0.0], [Vector3(0.02, 0.36, 0.40), -0.98, 0.0, 0.0]], "hand": [[0, 0, Vector3(0, 0.05, 0.60)], [1, 1, Vector3(0, 0.05, 0.60)]]}]

## coude d'un bras plié entre l'épaule et le poignet
func _elbow(sh: Vector3, wr: Vector3, away: Vector3) -> Vector3:
	var a: float = dims.upper; var b: float = dims.fore; var d := wr - sh; var l := clampf(d.length(), 0.12, (a + b) * 0.995); d = d.normalized()
	var k := (a * a + l * l - b * b) / (2.0 * l); var o := (away - d * away.dot(d)).normalized()
	return sh + d * k + o * sqrt(maxf(0.0, a * a - k * k))

var ski_pitch := 0.0                # skis inclinés par rapport au corps (bosses)
func pose(crouch: float, lean: float, tuck: float, t: float, push: float, brake: float, plant: float, plant_side: int, wobble: float, air := 0.0) -> void:
	if _tips_on: _tips_on = false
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
	var gk: Dictionary = GRAB[tr_kind]; var gw := smoothstep(0.0, 1.0, tr_grab)
	var fold: float = 0.18 + a * 0.12 + tuck * 0.85 + tr_tuck * 0.62 - tr_arch * 0.62 - tr_open * 0.10
	var torso_t := hips_t * Transform3D(Basis(Vector3.UP, tr_spin * 0.55 * (1.0 - 0.6 * gw) + float(gk.yaw) * gw) * _rx(lerpf(fold, maxf(fold * 0.5, 0.0) + float(gk.fold), gw)) * _rz(-lean * 0.55 + float(gk.roll) * gw), Vector3.ZERO)
	var hx := -(0.18 + a * 0.42 + tuck * 0.6) * 0.8
	var head_t := torso_t * Transform3D(Basis(Vector3.UP, tr_spin * 0.75) * _rx(hx - tr_tuck * 0.25 - tr_arch * 0.35) * _rz(lean * 0.3 - float(gk.roll) * gw * 0.7), dims.head)
	var plough := brake * 0.28
	var ski_t: Array[Transform3D] = []
	for s in 2:
		var sx := (0.13 + brake * 0.15) * (-1.0 if s == 0 else 1.0)
		var inner := maxf(0.0, -lean if s == 0 else lean)        # ski intérieur : un peu avancé, jambe moins repliée
		# chaque ski pivote sur sa propre carre, au niveau de la neige
		var tr := Transform3D(lean_t.basis * Basis(Vector3.UP, plough if s == 0 else -plough), Vector3(sx, absf(sin(lean)) * 0.035, inner * 0.16))
		if absf(ski_pitch) > 0.002: tr.basis = tr.basis * _rx(-ski_pitch)
		if gw > 0.0:
			var q: Array = gk.ski[s]
			tr = Transform3D(tr.basis * Basis(Vector3.UP, float(q[2]) * gw) * _rx(float(q[1]) * gw) * _rz(float(q[3]) * gw), tr.origin + (q[0] as Vector3) * gw)
		var loose := maxf(maxf(absf(tr_spin) * 0.8, tr_tuck), tr_open * 0.5) * (1.0 - gw)      # en l'air les skis ne restent jamais parfaitement parallèles
		if loose > 0.01: tr = Transform3D(tr.basis * Basis(Vector3.UP, (0.10 if s == 0 else -0.07) * loose) * _rx((-0.16 if s == 0 else 0.05) * loose - tr_tuck * 0.12), tr.origin + Vector3(0, (0.07 if s == 0 else 0.0) * loose, (0.05 if s == 0 else -0.04) * loose))
		ski_t.append(tr)
		skis[s].transform = tr
	# le corps va chercher le ski si le bras est trop court
	var held := {}
	for h in gk.hand:
		var W: Vector3 = ski_t[h[1]] * (h[2] as Vector3); held[h[0]] = W
		var S: Vector3 = torso_t * Vector3((-1.0 if h[0] == 0 else 1.0) * dims.shoulder.x, dims.shoulder.y, dims.shoulder.z); var far: float = S.distance_to(W) - (dims.upper + dims.fore) * 0.97
		if far > 0.0 and gw > 0.0: var mv: Vector3 = (W - S).normalized() * far * gw; hips_t.origin += mv; torso_t.origin += mv; head_t.origin += mv
	com = hips_t.origin.y + 0.12
	var swing := sin(t * 5.0) * push
	var bend := [Vector3.ZERO, Vector3.ZERO]      # côté du coude, quand la main tient le ski
	var elbow := []
	var wrist := []
	var upper_b := []
	var lower_b := []
	for s in 2:
		var sg := -1.0 if s == 0 else 1.0
		var pl := sin(minf(1.0, plant) * PI) if plant_side == int(sg) else 0.0
		var ux := -0.72 - tuck * 0.85 + swing * 0.9 - pl * 0.55
		var uz := sg * (0.3 - tuck * 0.18) + sg * 0.44 * air + (sg * (0.75 + 0.45 * sin(t * 10.0 + s * 2.0)) * wobble)
		var el := -0.8 - tuck * 0.55 + pl * 0.35
		if air > 0.01:
			var lead := tr_spin * sg                    # > 0 : bras du côté où l'on tourne
			var sp := absf(tr_spin)
			ux = lerpf(ux, 0.55 if lead > 0.0 else -1.25, sp * 0.9); uz = lerpf(uz, sg * (0.85 if lead > 0.0 else -0.25), sp * 0.9); el = lerpf(el, -1.25, sp * 0.8)
			ux = lerpf(ux, -1.15, tr_tuck); uz = lerpf(uz, sg * 0.10, tr_tuck); el = lerpf(el, -1.0, tr_tuck)
			ux = lerpf(ux, -2.55, tr_arch); uz = lerpf(uz, sg * 0.45, tr_arch); el = lerpf(el, -0.25, tr_arch)
			ux = lerpf(ux, -0.45, tr_open); uz = lerpf(uz, sg * 1.25, tr_open); el = lerpf(el, -0.45, tr_open)
			if gw > 0.0 and not held.has(s): ux = lerpf(ux, 0.35, gw); uz = lerpf(uz, sg * 2.05, gw); el = lerpf(el, -0.5, gw)      # bras libre lancé en l'air
		var sh: Vector3 = dims.shoulder
		var up_t := torso_t * Transform3D(_rx(ux) * _rz(uz), Vector3(sg * sh.x, sh.y, sh.z))
		var lo_t := up_t * Transform3D(_rx(el), Vector3(0, -dims.upper, 0))
		var wr_t := lo_t * Transform3D(_rx(1.3 + tuck * 0.95 - swing * 0.7 - pl * 0.9), Vector3(0, -dims.fore, 0))
		elbow.append(lo_t.origin); wrist.append(wr_t.origin); upper_b.append(up_t.basis); lower_b.append(lo_t.basis)
		poles[s].transform = wr_t * Transform3D(_rz(-sg * 0.12), Vector3.ZERO)
		if tuck > 0.02 and air < 0.5:      # schuss : bâtons coincés sous les bras, pointes vers l'arrière
			var y := lean_t.basis * Vector3(-sg * 0.13, -0.02, 1.0).normalized(); var x := Vector3.UP.cross(y).normalized()
			poles[s].transform = Transform3D(poles[s].transform.basis.get_rotation_quaternion().slerp(Basis(x, y, x.cross(y)).orthonormalized().get_rotation_quaternion(), smoothstep(0.1, 0.8, tuck) * (1.0 - air * 2.0)), wr_t.origin)
		if gw > 0.0 and held.has(s):
			var S: Vector3 = up_t.origin; var W: Vector3 = (wrist[s] as Vector3).lerp(held[s], gw); var away := torso_t.basis * Vector3(sg * 0.9, 0.2, -0.6)
			W = S + (W - S).limit_length((dims.upper + dims.fore) * 0.99); elbow[s] = (elbow[s] as Vector3).lerp(_elbow(S, W, away), gw); wrist[s] = W; bend[s] = away
			var y := -(torso_t.basis * Vector3(sg * 0.75, 0.10, -0.65)).normalized(); var z := (torso_t.basis.y - y * torso_t.basis.y.dot(y)).normalized()      # bâton vers l'arrière et dehors
			poles[s].transform = Transform3D(poles[s].transform.basis.get_rotation_quaternion().slerp(Basis(y.cross(z), y, z).orthonormalized().get_rotation_quaternion(), gw), W)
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
		var pu := (upper_b[s] as Basis) * Vector3.FORWARD; var pl2 := (lower_b[s] as Basis) * Vector3.BACK
		if bend[s] != Vector3.ZERO: var bn: Vector3 = m2s.basis * (bend[s] as Vector3).normalized(); pu = pu.lerp(bn, gw); pl2 = pl2.lerp(-bn, gw)
		_aim(side.call("upperarm"), side.call("lowerarm"), elbow[s], Vector3.FORWARD, pu)
		_aim(side.call("lowerarm"), side.call("hand"), wrist[s], Vector3.BACK, pl2)
		var hn: String = side.call("hand"); var fn: String = side.call("lowerarm")
		_set_q(hn, _gpose(fn).basis * (rest[fn] as Transform3D).basis.inverse() * (rest[hn] as Transform3D).basis); _grip(s, 1.0 - gw if held.has(s) else 1.0)
	# jambes : IK à deux os vers la chaussure ; les genoux gardent 19 cm d'écart
	var splay := _splay(ski_t, lean, ankle_y, lt, ls)
	for s in 2:
		_leg(s, ski_t[s], (ski_t[s] as Transform3D).basis * Vector3.BACK + Vector3(1, 0, 0) * (-lean * 0.5 + (splay if s == 1 else -splay)))
	_released(false, null)

## jambe s (0 droite, 1 gauche) : de la hanche à la chaussure du ski st, genou vers kp
func _leg(s: int, st: Transform3D, kp: Vector3) -> void:
	var e := "_l" if s == 1 else "_r"
	var lt: float = dims.thigh
	var ls: float = dims.shin
	var fwd := st.basis * Vector3.BACK
	var upv := st.basis * Vector3.UP
	var ankle := st * Vector3(0, dims.ankle + 0.075, -0.045)
	var hip := _gpose("thigh" + e).origin
	var dv := ankle - hip
	var dist := minf(dv.length(), (lt + ls) * 0.999)
	dv = dv.normalized()
	kp = (kp - dv * kp.dot(dv)).normalized()
	var ca := (lt * lt + dist * dist - ls * ls) / (2.0 * lt * dist)
	var along := lt * clampf(ca, -1.0, 1.0)
	var hgt := sqrt(maxf(0.0, lt * lt - along * along))
	var knee := hip + dv * along + kp * hgt
	var ankle_t := hip + dv * dist
	_aim("thigh" + e, "calf" + e, knee, Vector3.BACK, kp)
	_aim("calf" + e, "foot" + e, ankle_t, Vector3.BACK, kp)
	# le collier de la chaussure suit le tibia (genou avancé, flexion de cheville)
	var kd := (st.affine_inverse() * knee - ANKLE).normalized()
	cuffs[s].basis = _frame(kd, Vector3.BACK) * _frame(Vector3.UP, Vector3.BACK).inverse()
	_aim("foot" + e, "ball" + e, ankle_t + fwd * dims.foot_len - upv * dims.foot_drop, Vector3.UP, upv)

# ------------------------------------------------------------------ chute
var _off := false
var _tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # pointes des bâtons (monde) : ils traînent au bout des dragonnes
var _tips_on := false

func _released(on: bool, doll: Ragdoll) -> void:
	if on:
		for s in 2: (skis[s].get_child(0) as Node3D).global_transform = doll.free_ski(s)
	elif _off:
		for s in 2: (skis[s].get_child(0) as Node3D).transform = Transform3D()
	_off = on

## corps désarticulé ; w = 1 : entièrement livré à la chute, 0 : pose normale (appeler pose() juste avant)
func pose_doll(doll: Ragdoll, u: float, w: float, skis_off: bool, dt: float) -> void:
	var inv := global_transform.affine_inverse(); var m := m2s.affine_inverse()
	var pts := doll.points(u); var st: Array[Transform3D] = [doll.ski(0, pts), doll.ski(1, pts)]
	var P: Array[Vector3] = []
	for q in pts: P.append(inv * q)
	for s in 2:
		st[s] = inv * st[s]
		var e := "_l" if s == 1 else "_r"
		for k in [[Ragdoll.HIP, "thigh"], [Ragdoll.SHO, "upperarm"], [Ragdoll.ELB, "lowerarm"], [Ragdoll.WRI, "hand"], [Ragdoll.KNE, "calf"]]:
			P[k[0] + s] = (m * _gpose(k[1] + e).origin).lerp(P[k[0] + s], w)
		st[s] = skis[s].transform.interpolate_with(st[s].orthonormalized(), w)
	P[Ragdoll.HEAD] = (m * _gpose("head").origin + Vector3(0, 0.02, 0.03)).lerp(P[Ragdoll.HEAD], w)
	for i in P.size(): P[i] = m2s * P[i]
	# bassin et buste : repères bâtis sur les hanches et les épaules
	var hm := (P[0] + P[1]) * 0.5; var sm := (P[2] + P[3]) * 0.5; var up := (sm - hm).normalized()
	var fr := func(left: Vector3) -> Basis: var z := left.cross(up).normalized(); return Basis(up.cross(z).normalized(), up, z)
	var bh: Basis = fr.call(P[1] - P[0]); var bt: Basis = fr.call(P[3] - P[2])
	var r0: Transform3D = rest["pelvis"]; var off := ((rest["thigh_l"] as Transform3D).origin + (rest["thigh_r"] as Transform3D).origin) * 0.5 - r0.origin
	var pp := sk.get_bone_parent(bi["pelvis"]); var pinv := sk.get_bone_global_pose(pp).affine_inverse() if pp >= 0 else Transform3D()
	sk.set_bone_pose_position(bi["pelvis"], pinv * (hm - bh * off))
	_set_q("pelvis", bh * r0.basis)
	var qh := bh.get_rotation_quaternion(); var qt := bt.get_rotation_quaternion()
	for k in [["spine_01", 0.4], ["spine_02", 0.75], ["spine_03", 1.0]]: _set_q(k[0], Basis(qh.slerp(qt, k[1])) * (rest[k[0]] as Transform3D).basis)
	var hu := (P[Ragdoll.HEAD] - sm).normalized(); var hz := (bt.z - hu * bt.z.dot(hu)).normalized()
	var qn := (Basis(hu.cross(hz), hu, hz) * _rx(-0.30)).get_rotation_quaternion()
	_set_q("neck_01", Basis(qt.slerp(qn, 0.5)) * (rest["neck_01"] as Transform3D).basis)
	_set_q("head", Basis(qn) * (rest["head"] as Transform3D).basis)
	for s in 2:
		var e := "_l" if s == 1 else "_r"
		var eb := P[Ragdoll.ELB + s] - (P[Ragdoll.SHO + s] + P[Ragdoll.WRI + s]) * 0.5
		if eb.length() < 0.01: eb = -bt.z
		_aim("upperarm" + e, "lowerarm" + e, P[Ragdoll.ELB + s], Vector3.FORWARD, eb)
		_aim("lowerarm" + e, "hand" + e, _gpose("lowerarm" + e).origin + P[Ragdoll.WRI + s] - P[Ragdoll.ELB + s], Vector3.BACK, -eb)
		skis[s].transform = st[s]
		var ks := P[Ragdoll.KNE + s] - (P[Ragdoll.HIP + s] + m2s * (st[s] * ANKLE)) * 0.5
		_leg(s, m2s * st[s], ks if ks.length() > 0.01 else bh.z)
		_set_q("hand" + e, _gpose("lowerarm" + e).basis * (rest["lowerarm" + e] as Transform3D).basis.inverse() * (rest["hand" + e] as Transform3D).basis)
		_drag_pole(s, m * _gpose("hand" + e).origin, w, doll, dt); _grip(s, 1.0)
	_tips_on = true
	_released(skis_off, doll)

## le poing s'aligne sur le bâton (le poignet plie, 65° au plus) et le bâton passe au creux des doigts, pas par le poignet
func _grip(s: int, k: float) -> void:
	var e := "_l" if s == 1 else "_r"; var h := _gpose("hand" + e)
	if not _fist.has(s):
		var a := _gpose("middle_01" + e).origin; var b := _gpose("middle_02" + e).origin; var c := _gpose("middle_03" + e).origin
		var q := (b - a).cross(c - b).normalized(); if q.dot(m2s.basis * poles[s].transform.basis.y) < 0.0: q = -q
		_fist[s] = [h.affine_inverse() * ((a + b + c) / 3.0), h.basis.inverse() * q]      # creux et axe du poing, dans le repère de la main
	var ax: Vector3 = (h.basis * (_fist[s][1] as Vector3)).normalized(); var up := (m2s.basis * poles[s].transform.basis.y).normalized()
	var n := ax.cross(up); var g := minf(ax.angle_to(up), 1.13) * k
	if n.length() > 0.001 and g > 0.001: _set_q("hand" + e, Basis(n.normalized(), g) * h.basis); h = _gpose("hand" + e)
	poles[s].transform.origin = m2s.affine_inverse() * (h * (_fist[s][0] as Vector3))

func _drag_pole(s: int, hand: Vector3, w: float, doll: Ragdoll, dt: float) -> void:
	var h := global_transform * hand; var held := poles[s].transform
	if not _tips_on or _tips[s].distance_to(h) > 4.0: _tips[s] = global_transform * (held * Vector3(0, -1.2, 0))
	var tip := _tips[s] + Vector3(0, -3.0 * dt, 0); tip = h + (tip - h).normalized() * 1.2
	var g := doll.hf.height(tip.x, tip.z) + 0.03
	for i in 3:
		if tip.y < g: tip.y = g; tip = h + (tip - h).normalized() * 1.2
	_tips[s] = tip
	var d := (global_transform.basis.inverse() * (tip - h)).normalized()
	var z := held.basis.z - d * held.basis.z.dot(d)
	if z.length() < 0.05: z = held.basis.x
	z = z.normalized(); var y := -d
	poles[s].transform = held.interpolate_with(Transform3D(Basis(y.cross(z), y, z).orthonormalized(), hand), w)
