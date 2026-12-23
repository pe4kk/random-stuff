## Physique de glisse (portée du jeu web) : carving limité par l'adhérence, dérapage, frottements,
## schuss, chasse-neige, sauts, chocs dosés (glisser, vaciller, tomber), chutes confiées à Ragdoll. Pas fixe de 1/120 s.
## Repère : X = est, Z = sud, Y = haut ; cap (yaw) = atan2(x, z).
class_name Skier
extends RefCounted

const G := 9.81
const SLOPE_BOOST := 1.45     # réglage de jeu : la pente « tire » plus que dans la réalité

var hf: HeightField
var mask: Mask
var forest: Forest
var rocks: Rocks
var station: Station
var solids: Solids
var parc: Parc
var rail := {}                   # rail ou box sous les skis (snowpark)
var riding := false
var rail_u := 0.0                # avancée le long du rail (m)
var rail_v := 0.0                # vitesse le long du rail
var rail_side := 0.0             # angle des skis avec le rail : 0 droit, ±PI/2 en travers
var rail_info := {}              # dernier rail : nom, points, longueur
var _rail := {}
var _rail_no := 0.0
var pivot := false               # posé à l'envers à bonne allure : les skis pivotent à plat, l'élan est gardé
var mogul := 0.0              # champ de bosses sous les skis (0..1)
var on_rock := 0               # matière sous les skis : 0 neige, 1 roche, 2 toit enneigé, 3 dessus d'un objet
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var grounded := true
var air_time := 0.0
var crash_t := 0.0
var crash_msg := ""
var lean := 0.0
var skid := 0.0
var carve := 0.0
var on_piste := 1.0
var compress := 0.0
var normal := Vector3.UP
var tuck := 0.0
var brake := 0.0
var push := 0.0
var t := 0.0
var plant := 1.0
var plant_side := 0
var events: Array[String] = []
var _jump_held := false
var _turn_sign := 0
var _edge_loss := 0.0
var _warned := false
const RISE := 1.0              # durée du relevé
var doll: Ragdoll = null       # le corps, pendant une chute
var rising := false
var wobble := 0.0              # déséquilibre 0..1
var safe := 0.0                # un instant sans nouvelle chute après s'être relevé
var force := 1.0               # violence de la dernière chute 0..1
var thud := 0.0
var _thud_ref := 0.0            # après un choc, le suivant doit être franc : un corps coincé ne tambourine pas
var _skip := false
const EDGE := 60.0              # bande interdite au bord du terrain détaillé (m)
var _branch := 0.0
var near_i := -1                 # sapin en train d'être frôlé
var near_d := 0.0
var jolt_free := 1.2            # petits gradins amortis par les genoux (m/s)
var jolt_max := 7.0
var _jolt := 0.0                # chocs récents contre une face de rocher
var shaken := -1                # dernier sapin secoué
var over := 0.0               # braquage forcé trop longtemps à haute vitesse : la carre dérape
var takeoff := Vector3.ZERO
var spin := 0.0
# --- poudreuse
var floaty := 0.0              # 0 enfoncé .. 1 les skis déjaugent
var deep := 0.0                # hors-piste sous les skis (0..1), lissé
var sink := 0.0                # enfoncement affiché (m)
var rhythm := 0                # virages enchaînés en cadence
var _since := 9.0              # temps depuis le dernier changement de côté
# --- figures : rotation (←→), salto (↑ avant, ↓ arrière, appuyés une fois en l'air), grab (Espace en l'air)
var flip := 0.0                # angle du salto (rad), + vers l'avant ; 0 debout
var flip_way := 0
var eta := 0.0                 # temps restant avant le sol
var big := false               # saut assez long pour une figure
var meant := false             # rotation voulue
var spin_v := 0.0              # vitesse de rotation (rad/s)
var grab := 0.0                # 0..1, main sur le ski
var grab_kind := 0             # 0 safety, 1 mute, 2 tail, 3 truck driver
var grabs := {}                # grabs tenus pendant ce saut : numéro -> secondes
var _flips := 0.0              # total de salto du saut (rad)
var _hold_flip := 0.0
var _fresh := {}               # touches relâchées depuis le décollage
var _grab_n := 0
var _hang := 0.0               # secoué par les bosses
var _shakes := 0
var jump_info := {}           # dernier saut : durée, longueur, rotation
var _stuck := 0.0
var _flutter := 0.0
var _hunch := 0.0
var _popped := false
var _need_release := false     # Espace encore tenu après le décollage : pas de second saut à la réception
var _free := 0.0              # quelques instants sans obstacles pour sortir d'un blocage

func _init(h: HeightField, m: Mask, f: Forest) -> void:
	hf = h; mask = m; forest = f

## sol sous (x, z) : la neige, ou ce qui dépasse d'elle (dalle, paroi, toit) sans être plus haut qu'une marche
func _h(x: float, z: float) -> float:
	var g := hf.height(x, z)
	if solids == null or not solids.near(x, z): return g
	return maxf(g, solids.ground(x, z, pos.y + 0.35)[0])

func _n() -> Vector3:
	on_rock = 0
	if solids != null and solids.near(pos.x, pos.z):
		var g: Array = solids.ground(pos.x, pos.z, pos.y + 0.35)
		if g[0] > hf.height(pos.x, pos.z) + 0.01:
			on_rock = g[1]; var e := 0.35; var lim := 0.6
			var f := func(x: float, z: float) -> float: return clampf(_h(x, z), g[0] - lim, g[0] + lim)       # au bord d'une dalle, la chute n'incline pas le skieur
			return Vector3(f.call(pos.x - e, pos.z) - f.call(pos.x + e, pos.z), 2.0 * e, f.call(pos.x, pos.z - e) - f.call(pos.x, pos.z + e)).normalized()
	mogul = hf.bumpy(pos.x, pos.z)
	if mogul <= 0.02: return hf.normal(pos.x, pos.z)
	return hf.base_normal(pos.x, pos.z).lerp(hf.normal(pos.x, pos.z, 0.9), 1.0 - 0.6 * mogul).normalized()      # les jambes avalent une partie de la bosse

## rotation du salto : autour d'un axe horizontal en travers du vol
func _flip_basis(a := flip) -> Basis:
	if absf(a) < 0.001: return Basis()
	var h := Vector3(vel.x, 0, vel.z)
	if h.length() < 0.5: h = Vector3(sin(yaw), 0, cos(yaw))
	return Basis(Vector3.UP.cross(h.normalized()), a)

func speed() -> float:
	return vel.length()

func place(x: float, z: float, y_aw: float) -> void:
	_jolt = 0.0
	pos = Vector3(x, hf.height(x, z), z)
	vel = Vector3.ZERO
	yaw = y_aw
	grounded = true
	crash_t = 0.0
	doll = null; rising = false; wobble = 0.0; safe = 0.0
	lean = 0.0; skid = 0.0; compress = 0.0
	_edge_loss = 0.0; _jump_held = false; over = 0.0; _stuck = 0.0; _free = 0.0; spin = 0.0; _need_release = false
	flip = 0.0; flip_way = 0; grab = 0.0; spin_v = 0.0; _hang = 0.0; _shakes = 0; riding = false; pivot = false
	floaty = 0.0; sink = 0.0; deep = 0.0; rhythm = 0; _since = 9.0

## chute : le corps part avec l'élan qu'il avait (v), plus une poussée en haut (buste) ou en bas (skis arrêtés net)
func _crash(msg: String, v := Vector3.INF, high := Vector3.ZERO, low := Vector3.ZERO) -> void:
	riding = false
	_jolt = 0.0
	if crash_t > 0.0: return
	if v == Vector3.INF: v = vel
	crash_t = RISE; crash_msg = msg; wobble = 0.0; rising = false; _skip = false
	var f := Vector3(sin(yaw), 0, cos(yaw)); f = (f - normal * f.dot(normal)).normalized()
	var turn := _flip_basis(); var c := normal * 0.95
	force = clampf((v.length() + high.length() + low.length()) / 22.0, 0.25, 1.0)
	doll = Ragdoll.new(hf, pos + c - turn * c, turn * Basis(normal.cross(f), normal, f) * Basis(Vector3.BACK, -lean * 0.8), v); flip = 0.0; flip_way = 0; grab = 0.0
	doll.push(high, low)
	if v.length() > 13.0: doll.release()              # au-dessus de 47 km/h, les fixations lâchent
	events.append("crash")

## déséquilibre : on perd de la vitesse et de la précision un instant, puis on se rattrape
func _stagger(k: float) -> void:
	if wobble < 0.35: events.append("stagger")
	wobble = maxf(wobble, clampf(k, 0.3, 1.0))

func _fall(dt: float, inp: Dictionary) -> void:
	grounded = true; skid = minf(1.0, speed() / 8.0); carve = 0.0; tuck = 0.0; brake = 0.0; push = 0.0; compress = 0.0; over = 0.0
	if not rising:
		doll.step(dt, self)
		vel = doll.vel; pos = Vector3(doll.com.x, 0, doll.com.z)
		pos.y = doll.com.y - 0.3; var g := _h(pos.x, pos.z); pos.y = maxf(g, doll.com.y - 0.95); normal = hf.normal(pos.x, pos.z)
		if station != null: station.props.touch(self, dt)
		_thud_ref = maxf(0.0, _thud_ref - 8.0 * dt)
		if doll.thud > 3.0 + _thud_ref and doll.t > 0.15: thud = doll.thud; events.append("thud"); _thud_ref = _thud_ref * 0.5 + thud * 1.2
		doll.thud = 0.0
		# une nouvelle pression sur Espace ou schuss, une fois ralenti, abrège l'attente
		var key: bool = inp.jump or inp.push > 0.5
		if not key: _skip = true
		var hurry: bool = _skip and key and doll.t > 0.9 and vel.length() < 9.0
		if doll.calm > 0.3 or hurry or (doll.t > 4.5 and vel.length() < 4.0) or doll.t > 7.0:
			rising = true; pos.y = g; vel = Vector3.ZERO; lean = 0.0; yaw = _way_out(); safe = 1.2; events.append("rise")
		return
	crash_t -= dt * (1.5 if inp.push > 0.5 or inp.jump else 1.0)
	if crash_t <= 0.0:
		crash_t = 0.0; doll = null; rising = false; _jump_held = false; _need_release = inp.jump; _stuck = 0.0; _edge_loss = 0.0

## se relève tourné vers la pente, ou vers le passage libre le plus proche
func _way_out() -> float:
	var base := atan2(normal.x, normal.z) if normal.y < 0.998 else yaw
	for o in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var ok := true
		for d in [1.5, 3.0, 5.0]:
			var x: float = pos.x + sin(base + o) * d; var z: float = pos.z + cos(base + o) * d
			if forest.nearest(x, z, 3.0).d < 1.5 or (rocks != null and rocks.probe(Vector3(x, hf.height(x, z) + 0.6, z), 0.7) != Vector3.ZERO) or (solids != null and solids.wall(Vector2(x, z), 0.8, pos.y - 1.0, pos.y + 1.5).size() > 0): ok = false
		if ok: return base + o
	return base

## inp : steer (-1 gauche … 1 droite), tuck, brake, push (0..1), jump (bool)
func step(dt: float, inp: Dictionary) -> void:
	t += dt
	plant = minf(1.0, plant + dt / 0.45)
	tuck += (inp.tuck - tuck) * minf(1.0, dt * 6.0)
	brake += (inp.brake - brake) * minf(1.0, dt * 8.0)
	push += ((1.0 if inp.push > 0.0 and speed() < 13.0 else 0.0) - push) * minf(1.0, dt * 5.0)

	wobble = maxf(0.0, wobble - dt / 0.9)
	safe = maxf(0.0, safe - dt)
	if crash_t > 0.0: _fall(dt, inp); return
	_rail_no = maxf(0.0, _rail_no - dt)
	if riding: _slide(dt, inp, inp.steer); return

	var on_p := mask.piste(pos.x, pos.z)
	on_piste = on_p
	var steer: float = inp.steer * (1.0 - 0.35 * wobble)
	if grounded: steer *= 1.0 - 0.52 * tuck * smoothstep(12.5, 23.0, speed())      # recroquevillé et très vite, on ne tourne plus guère : il faut se relever

	if grounded:
		var n := _n()
		normal = n
		flip = 0.0; flip_way = 0; spin_v = 0.0; grab = maxf(0.0, grab - dt * 6.0)
		var d := Vector3(sin(yaw), 0, cos(yaw))
		d = (d - n * d.dot(n)).normalized()
		var l := n.cross(d)                                # gauche
		var sp := vel.length()
		var vf := vel.dot(d)
		var vl := vel.dot(l)
		var abs_s := absf(steer)
		var R := 38.0 - 27.0 * abs_s - 6.0 * brake
		var N := G * n.y + maxf(0.0, compress) * 2.0
		var powder := 1.0 - on_p
		var grip := (1.25 + 0.35 * abs_s) * (1.0 - 0.14 * powder) * (1.0 - 0.65 * brake) * N
		# poudreuse : lent, on s'enfonce et ça freine ; avec de l'élan les skis remontent et ça file
		var fl := smoothstep(3.5, 10.0, sp) * (1.0 - 0.7 * brake)
		floaty += (fl - floaty) * minf(1.0, dt * (2.2 if fl > floaty else 3.5))
		deep += ((powder if on_rock == 0 else 0.0) * (1.0 - mogul) - deep) * minf(1.0, dt * 6.0)
		var rise := smoothstep(0.0, 0.25, _since) * (1.0 - smoothstep(0.25, 0.75, _since))      # allègement entre deux virages
		sink += (deep * (lerpf(0.17, 0.035, floaty) + 0.06 * carve - 0.05 * rise * floaty) - sink) * minf(1.0, dt * 9.0)
		_since += dt
		if _since > 2.6: rhythm = 0
		var yaw_rate := -steer * (absf(vf) / R)
		# virage limité par l'adhérence : à grande vitesse le rayon s'élargit, pas de chute pour un coup de direction
		if absf(vf) > 1.0:
			# les carres doivent fournir le virage ET retenir la gravité de côté : |a_virage - g_côté| <= adhérence
			var lim := grip * (0.95 + 0.6 * brake) * (1.0 + 0.12 * over)
			var g_side := -G * SLOPE_BOOST * l.y
			yaw_rate = clampf(yaw_rate * vf, minf(g_side - lim, 0.0), maxf(g_side + lim, 0.0)) / vf
		yaw_rate += -steer * 1.9 * maxf(0.0, 1.0 - sp / 9.0)     # pivot à basse vitesse
		yaw_rate += -steer * brake * 1.2                          # dérapage piloté
		# au-delà de 100 km/h en schuss, les skis flottent : il faut corriger
		_flutter += dt; yaw_rate += tuck * smoothstep(26.0, 36.0, sp) * 0.16 * (sin(_flutter * 2.3) + 0.6 * sin(_flutter * 3.7 + 1.0))
		yaw += yaw_rate * dt
		# doser : un appui à fond et prolongé à plus de 55 km/h fait déraper (vitesse perdue, jamais de chute)
		over = move_toward(over, smoothstep(0.72, 1.0, abs_s) * smoothstep(14.0, 21.0, sp), dt / (0.8 if abs_s > 0.7 else 0.3))
		var a := (Vector3(0, -G, 0) + n * (G * n.y)) * SLOPE_BOOST
		var a_lat := -vl * (9.0 if not pivot else 0.25)
		var sk := 0.0
		if absf(a_lat) > grip:
			sk = minf(1.0, (absf(a_lat) - grip) / (grip + 1.0))
			a_lat = signf(a_lat) * grip
		sk = maxf(sk, 0.5 * over)
		a += l * a_lat
		var flat := 1.0 - smoothstep(0.004, 0.012, 1.0 - n.y)        # replat : la glisse se maintient mieux
		var mu := 0.022 * (1.0 - lerpf(0.45, 0.68, on_p) * flat) + 0.03 * powder * (1.0 - 0.7 * floaty) + 0.15 * brake + 0.12 * sk + (0.28 if on_rock == 1 or on_rock == 3 else 0.0)      # les semelles raclent sur la roche
		var mg := mogul * smoothstep(0.03, 0.3, hf.bump(pos.x, pos.z))
		var cda := 0.55 - 0.3 * tuck + 0.25 * brake
		var drag := mu * N + (0.5 * 1.2 * cda / 42.0) * sp * sp + powder * ((1.0 - floaty) * (0.2 + 0.22 * sp) + floaty * 0.0078 * (1.0 - 0.25 * tuck) * sp * sp) * (1.0 - mogul) + mg * 0.011 * sp * sp + 0.012 * pow(maxf(0.0, sp - 28.0), 2.0)      # chaque bosse avalée coûte de l'élan
		if sp > 0.01:
			a -= vel * (minf(drag, sp / dt) / sp)
		if inp.push > 0.0 and sp < 13.0:
			# presque à l'arrêt : montée en canard, pour toujours pouvoir ressortir d'un creux
			a += d * ((4.4 * (1.0 - sp / 13.0) + 5.0 * maxf(0.0, 1.0 - sp / 3.0)) * inp.push)
		_hunch = _hunch + dt if absf(inp.steer) * tuck > 0.45 else maxf(0.0, _hunch - dt * 3.0)
		if _hunch > 0.35: a -= vel * (4.2 * tuck * absf(inp.steer) * smoothstep(11.0, 17.0, sp) / maxf(sp, 1.0))      # tourner sans se relever : les skis raclent
		if over > 0.02: a -= vel * (over * 2.6 / maxf(sp, 1.0))
		if brake > 0.05 and sp > 0.01:
			a -= vel * (minf(brake * 5.5, sp / dt) / sp)
		vel += a * dt
		# rampe de roche : l'élan qui bute contre la face se paie, même si les skis montent dessus
		_jolt *= exp(-dt / 0.05)
		if on_rock == 1: _jolt += maxf(0.0, -vel.dot(n) - jolt_free)
		vel -= n * vel.dot(n)
		if _jolt > jolt_max and safe <= 0.0: _crash("Rocher !", vel * 0.8 + n * 0.8, Vector3.ZERO, -vel * 0.25); return
		if _jolt > 2.4 and wobble < 0.2: vel *= 1.0 - 0.05 * _jolt; _stagger(_jolt / 6.0); events.append("bump")
		if on_rock == 1 or on_rock == 3: sk = maxf(sk, 0.7)
		skid += (maxf(sk, brake * minf(1.0, sp / 6.0)) - skid) * minf(1.0, dt * 10.0)
		carve += (minf(1.0, abs_s * sp / 14.0) * (1.0 - sk) - carve) * minf(1.0, dt * 6.0)
		var sgn := 1 if steer > 0.3 else (-1 if steer < -0.3 else 0)
		if sgn != 0 and sgn != _turn_sign and sp > 2.5:
			plant = 0.0; plant_side = -1 if sgn > 0 else 1
			# en cadence dans la poudre, la neige tassée renvoie de l'élan à chaque changement de virage
			if deep > 0.5 and _since > 0.55 and _since < 2.4:
				rhythm += 1; vel += d * 1.1 * floaty * (1.0 - brake) * (1.0 - smoothstep(20.0, 26.0, sp)); events.append("bounce")
			_since = 0.0
		if sgn != 0: _turn_sign = sgn
		if sk > 0.85 and sp > 20.0 and brake < 0.3: _edge_loss += dt
		else: _edge_loss = maxf(0.0, _edge_loss - dt * 3.0)
		if _edge_loss > 0.5 and not _warned:
			_warned = true; events.append("edgewarn")
		if _edge_loss > 0.08: lean += (randf() - 0.5) * 0.12
		if _edge_loss == 0.0: _warned = false
		if _edge_loss > 1.6 and n.y < 0.975:
			_edge_loss = 0.0; _warned = false; _crash("Perte de carre !", vel, -n.cross(d) * signf(lean) * 1.5, Vector3.ZERO)
		var lat_acc := vf * yaw_rate
		var target_lean := clampf(atan2(lat_acc, G), -0.95, 0.95)
		lean += (target_lean - lean) * minf(1.0, dt * 8.0)
		pos += vel * dt
		var ty := _h(pos.x, pos.z)
		if ty < pos.y - 0.22 - 2.5 * sp * dt: _take_off()                    # bord de dalle ou de toit : on tombe, on ne se téléporte pas
		elif sp > 8.0 and _lifts_off(sp):
			if _jump_held: _pop(n); _need_release = true        # Espace tenu sur la lèvre : l'impulsion part au bon moment
			_take_off()
		elif parc != null and sp > 2.5 and _on_ramp():
			vel.y = maxf(vel.y, 0.0); _take_off()                                   # bout de l'élan d'un rail : même doucement, on passe dessus
		else:
			pos.y = ty if ty - pos.y < 0.04 + 1.1 * sp * dt else pos.y + 0.03 + 0.8 * sp * dt      # une marche se monte en douceur
		if not inp.jump: _need_release = false
		var hold: bool = inp.jump and not _need_release
		if hold and grounded: _jump_held = true
		if hold and grounded: compress = minf(1.0, compress + dt * 3.0)
		if not inp.jump and _jump_held:
			_pop(n); _take_off()
		if not inp.jump: compress *= exp(-dt * 6.0)
	else:
		var sp := vel.length()
		vel.y -= G * dt
		var cda := 0.5 - 0.25 * tuck
		vel *= 1.0 - (0.5 * 1.2 * cda / 80.0) * sp * dt
		_tricks(dt, inp, steer)
		var tw := _spin(dt, steer)
		if inp.jump and not _popped and not _need_release and air_time < 0.15: _pop(normal); _need_release = true; eta = _air_left(); big = big or eta > 0.85
		yaw += tw; spin += tw
		air_time += dt
		pos += vel * dt
		lean *= exp(-dt * 3.0)
		if parc != null and _rail_no <= 0.0 and _catch(dt): return
		var ty := _h(pos.x, pos.z)
		if pos.y <= ty:
			pos.y = maxf(pos.y, ty - 0.3); var n := _n(); var hard := on_rock == 1 or on_rock == 3
			normal = n
			var vn := vel.dot(n)
			var impact := maxf(0.0, -vn)
			vel -= n * vn
			pos.y = minf(ty, pos.y + 0.12)
			grounded = true; _popped = false; _jump_held = false
			compress = -minf(1.0, impact / 9.0)
			var d := Vector3(sin(yaw), 0, cos(yaw))
			var hv := Vector3(vel.x, 0, vel.z)
			var hs := hv.length()
			var align := absf(d.dot(hv) / hs) if hs > 1.0 else 1.0
			pivot = hs > 5.0 and (air_time > 0.25 or _rail_no > 0.0) and d.dot(hv) < -0.4 * hs      # seulement ici : un virage très freiné ne doit pas perdre ses carres
			var up_err := absf(wrapf(flip, -PI, PI))                    # salto : à quel point il lui manque du tour
			if inp.jump: _need_release = true                           # grab encore tenu : pas de saut préparé en se posant
			if up_err > 1.15: _crash("Salto trop court !", vel, normal * 0.5); return
			if absf(flip) > PI: _flips += TAU * signf(flip)
			if up_err > 0.55: vel *= 0.82; _stagger(0.8)
			if impact > (10.0 if hard else 15.0) or (hs > 9.0 and align < (0.56 if meant and absf(spin) > 2.0 else 0.35) and air_time > 0.9):
				var f := vel; _crash(("Atterri sur la roche" if hard else "Réception trop violente") if impact > (10.0 if hard else 15.0) else "Réception de travers", f + n * minf(2.5, impact * 0.15), f * 0.05, -f * 0.25)
			else:
				var clean := align > 0.94
				vel *= 1.0 - minf(0.25, impact * 0.015) * (0.3 if clean else 1.0)
				if clean: vel = vel.normalized() * maxf(vel.length(), hs * 0.985)      # réception dans l'axe : l'élan est gardé
				if air_time > 0.7:
					jump_info = {"t": air_time, "d": Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length(), "spin": absf(spin), "clean": clean and up_err < 0.55, "trick": trick()}
					if clean: vel *= 1.03                   # petite récompense pour une réception dans l'axe
					events.append("jumped")
				if align < 0.65 and hs > 6.0: vel *= 0.72; over = 1.0; skid = 1.0; _stagger(0.7)        # presque de travers : gros dérapage, pas une chute
				if impact > 3.0: events.append("land")
				if impact > (5.5 if hard else 10.5): _stagger((impact - (4.0 if hard else 8.0)) / 7.0)
				if hs > 2.0 and align > 0.4:
					var target := atan2(hv.x, hv.z)
					var fwd := target if d.dot(hv) >= 0.0 else target + PI
					yaw += wrapf(fwd - yaw, -PI, PI) * 0.5
	# pas de marche arrière : les skis pivotent dans le sens de la pente
	var dd := Vector3(sin(yaw), 0, cos(yaw))
	var back := grounded and crash_t <= 0.0 and vel.dot(dd) < -1.0
	if not grounded or crash_t > 0.0 or speed() < 3.0: pivot = false
	if back or pivot:
		var tg := atan2(vel.x, vel.z)
		var dy := wrapf(tg - yaw, -PI, PI)
		yaw += signf(dy) * minf(absf(dy), dt * (6.0 if pivot else 4.0))
		if absf(dy) < 0.25: pivot = false
	# bloqué contre un sapin ou un rocher : après 1,5 s de poussée, on glisse vers l'aval en traversant l'obstacle
	_free = maxf(0.0, _free - dt)
	if inp.push > 0.0 and grounded and speed() < 0.8: _stuck += dt
	else: _stuck = maxf(0.0, _stuck - dt * 0.5)
	if _stuck > 1.5:
		_stuck = 0.0; _free = 2.5
		var dn := Vector3(normal.x, 0, normal.z)
		if dn.length() > 0.03:
			yaw = atan2(dn.x, dn.z); vel += dn.normalized() * 3.0
	_branch = maxf(0.0, _branch - dt)
	_collide(dt)
	if parc != null and grounded and crash_t <= 0.0: _graze()
	compress += (0.0 - compress) * minf(1.0, dt * 4.0)
	# foncer tout droit dans les bosses secoue de plus en plus ; tourner ou freiner remet d'aplomb
	var sh := speed()
	if mogul > 0.3 and sh > 14.0: _hang += dt * smoothstep(14.0, 21.0, sh) * (1.0 - 0.85 * clampf(absf(steer) * 1.6 + brake, 0.0, 1.0))
	_hang = maxf(0.0, _hang - dt * (0.9 if mogul < 0.3 or sh < 13.0 else (0.5 * clampf(absf(steer) * 1.6 + brake, 0.0, 1.0))))
	if _hang <= 0.0: _shakes = 0
	if _hang > 1.3 and grounded and crash_t <= 0.0:
		_shakes += 1; _hang = 0.55; vel *= 0.93; _stagger(0.45 + 0.15 * _shakes)
		if _shakes >= 4 and sh > 18.0 and safe <= 0.0: _shakes = 0; _hang = 0.0; _crash("Secoué par les bosses !", vel, normal * 0.6 + vel * 0.06)

# ---------------------------------------------------------------- rails et box
func _on_ramp() -> bool:
	for r in parc.rails_at(pos.x, pos.z):
		var q := Vector2(pos.x, pos.z) - (r.o as Vector2); var u := q.dot(r.f)
		if u > -0.25 and u < 0.3 and absf(q.dot(r.w)) < r.hw + 0.5 and Vector2(vel.x, vel.z).dot(r.f) > 2.2: return true
	return false

## en l'air près d'un rail : on y est guidé, puis on s'y pose
func _catch(dt: float) -> bool:
	for r in parc.rails_at(pos.x, pos.z):
		var q := Vector2(pos.x, pos.z) - (r.o as Vector2); var u := q.dot(r.f); var v := q.dot(r.w); var hv := Vector2(vel.x, vel.z); var vf := hv.dot(r.f); var vw := hv.dot(r.w)
		if vf < 2.0 or absf(vw) > vf * 0.7 or u > r.b - 0.4: continue
		var top := Parc.rail_y(r, maxf(u, r.a)); var rel := pos.y - top
		if rel < -0.4 or absf(v) > 1.6: continue
		var side: float = (clampf(-v * 6.0, -3.0, 3.0) - vw) * minf(1.0, dt * 9.0); vel += Vector3(r.w.x, 0, r.w.y) * side      # un peu d'aide pour viser
		if absf(v) > r.hw + 0.5: continue
		if _popped and flip_way == 0 and flip == 0.0 and rel > 0.05 and u > -2.0:                  # sauté trop fort pour la longueur : on retombe un peu plus vite, pour se poser dessus
			var T := (vel.y + sqrt(maxf(0.0, vel.y * vel.y + 2.0 * G * rel))) / G
			if u + vf * T > lerpf(r.a, r.b, 0.55): vel.y -= 13.0 * dt
		if u < r.a - 0.15: continue
		var slope := (Parc.rail_y(r, u + 0.3) - Parc.rail_y(r, u)) / 0.3
		if not (rel <= 0.05 and vel.y - slope * vf <= 0.5) and not (not _popped and air_time < 0.4 and rel < 0.5): continue
		if absf(wrapf(flip, -PI, PI)) > 1.15: _crash("Salto trop court !", vel * 0.8, normal * 0.5); return true
		var tr := trick()
		if tr.flips > 0: jump_info = {"t": air_time, "d": Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length(), "spin": absf(spin), "clean": true, "trick": tr}; events.append("jumped")
		rail = r; riding = true; rail_u = maxf(u, r.a); rail_v = vf * sqrt(1.0 + slope * slope); rail_side = wrapf(yaw - r.yaw, -PI, PI)
		_rail = {"v": v, "y": rel, "base": 0.0 if absf(rail_side) < PI / 2.0 else PI * signf(rail_side), "deg": roundi(absf(spin) / (PI / 2.0)) * 90 if tr.flips == 0 else 0, "t": 0.0, "slide": 0.0, "swap": 0, "way": 0.0, "u0": rail_u, "held": false}
		if not r.box: _rail.way = -signf(spin) if absf(spin) > 0.5 else (float(_turn_sign) if _turn_sign != 0 else 1.0)      # rail fin : on glisse en travers, du côté où l'on tournait
		flip = 0.0; flip_way = 0; big = false; eta = 1.0; compress = -0.35; _popped = false; _jump_held = false; _need_release = true; events.append("railon")
		return true
	return false

## sur le rail : flèche tenue = skis en travers de ce côté, Espace = sauter, le bout du rail = envol
func _slide(dt: float, inp: Dictionary, steer: float) -> void:
	var r := rail; var slope := (Parc.rail_y(r, minf(rail_u + 0.3, r.b)) - Parc.rail_y(r, rail_u - 0.3)) / (minf(rail_u + 0.3, r.b) - rail_u + 0.3); var c := 1.0 / sqrt(1.0 + slope * slope)
	var across := absf(sin(rail_side)); rail_v += (-G * SLOPE_BOOST * slope * c - signf(rail_v) * G * (0.03 + 0.05 * across)) * dt
	rail_u += rail_v * c * dt; _rail.t += dt; grab = maxf(0.0, grab - dt * 6.0)
	var left: float = (r.b - rail_u) / maxf(1.0, rail_v)
	if absf(steer) > 0.3:
		if signf(steer) != _rail.way:
			if _rail.way != 0.0 and _rail.slide > 0.1: _rail.swap += 1; events.append("trick")
			_rail.way = signf(steer)
	elif r.box: _rail.way = 0.0
	var goal: float = _rail.base - _rail.way * 1.48
	if left < 0.16 and not inp.jump: goal = roundf(rail_side / PI) * PI                      # au bout, on se remet dans l'axe
	var before := rail_side; rail_side = lerpf(rail_side, goal, 1.0 - exp(-dt * 13.0)); spin_v = (rail_side - before) / dt
	if across > 0.7: _rail.slide += dt
	_rail.v *= exp(-dt / 0.07); _rail.y *= exp(-dt / 0.05)
	var p := Parc.rail_at(r, rail_u); pos = p + Vector3(r.w.x, 0, r.w.y) * _rail.v + Vector3.UP * _rail.y
	var f3 := Vector3(r.f.x, slope, r.f.y).normalized(); vel = f3 * rail_v; yaw = r.yaw + rail_side; normal = Vector3(-slope * r.f.x, 1.0, -slope * r.f.y).normalized()
	on_piste = 1.0; mogul = 0.0; on_rock = 0; lean *= exp(-dt * 10.0); skid = 0.0; carve = 0.0; air_time = 0.0
	if not inp.jump: _need_release = false
	if inp.jump and not _need_release: _jump_held = true; compress = minf(1.0, compress + dt * 3.5)
	elif not _jump_held: compress *= exp(-dt * 6.0)
	if rail_u >= r.b or rail_v < 0.8: _leave(_jump_held)
	elif _jump_held and not inp.jump: _leave(true)

func _leave(pop: bool) -> void:
	var L: float = rail_u - _rail.u0; var sl: bool = _rail.slide > 0.25; var name := ("Slide" if sl else "50-50") + (" sur box" if rail.box else " sur rail")
	if _rail.swap > 0: name += " + swap" if _rail.swap == 1 else " + %d swaps" % _rail.swap
	if _rail.deg >= 180: name = "%d in, " % _rail.deg + name
	rail_info = {"name": name, "len": L, "t": _rail.t, "pts": 60 + int(L * 12.0) + (100 + int(minf(_rail.slide, 1.5) * 100.0) if sl else 0) + 150 * int(_rail.swap) + (int(_rail.deg) if _rail.deg >= 180 else 0)}
	riding = false; rail = {}; _rail_no = 0.35
	if pop: _pop(normal); _need_release = true
	var kept := _popped; _take_off(); _popped = kept
	if L > 2.5: events.append("railed")

## skis contre le flanc d'un rail : petit choc, on est repoussé, jamais de chute
func _graze() -> void:
	for r in parc.rails_at(pos.x, pos.z):
		var q := Vector2(pos.x, pos.z) - (r.o as Vector2); var u := q.dot(r.f); var v := q.dot(r.w); var lim: float = r.hw + 0.26
		if u < r.a or u > r.b or absf(v) > lim: continue
		var up := Parc.rail_y(r, u) - pos.y
		if up < 0.12 or up > 1.4: continue
		var sg := 1.0 if v >= 0.0 else -1.0; var w3 := Vector3(r.w.x, 0, r.w.y); var vw := vel.dot(w3) * sg; pos += w3 * sg * (lim - absf(v))
		if vw < 0.0:
			vel -= w3 * sg * vw * 1.15
			if vw < -1.8: vel *= 0.92; _stagger(minf(0.8, -vw / 9.0)); events.append("metal")
		return

## une grosse figure est en cours : salto, plus d'un tour, ou un tour avec grab, sur un vrai saut
func epic() -> bool:
	return not grounded and not riding and crash_t <= 0.0 and big and air_time + eta > 1.15 and (absf(_flips) + absf(flip) > 0.6 or absf(spin) > TAU * 1.12 or (absf(spin) > PI * 1.4 and grab > 0.3))

## le sol fuit-il plus vite que la chute libre ? (bosse, rupture de pente, tremplin)
func _lifts_off(sp: float) -> bool:
	# dans les bosses, les jambes gardent les skis au sol ; au-delà de 54 km/h elles ne suffisent plus et on décolle des crêtes
	if mogul > 0.2 and on_rock == 0:
		if sp < 15.0 or hf.bump(pos.x, pos.z) < 0.5: return false
		var nx := 1.6 / sp
		if hf.bump(pos.x + vel.x * nx, pos.z + vel.z * nx) > hf.bump(pos.x, pos.z) - 0.2: return false
		vel.y += minf(1.6, (sp - 15.0) * 0.25); return true
	var h0 := _h(pos.x, pos.z)
	var b := 1.2 / sp
	var vy := maxf(vel.y, (h0 - (hf.height(pos.x - vel.x * b, pos.z - vel.z * b) if on_rock == 0 else INF)) / b)
	for u in [0.05, 0.11, 0.2]:
		if h0 + vy * u - 0.5 * G * u * u < _h(pos.x + vel.x * u, pos.z + vel.z * u) + 0.8 * u: return false
	vel.y = vy
	return true

func _ground_soon(u: float) -> bool:
	return pos.y + vel.y * u - 0.5 * G * u * u < _h(pos.x + vel.x * u, pos.z + vel.z * u)

func _pop(n: Vector3) -> void:
	vel += n * (3.0 + 3.4 * clampf(compress, 0.0, 1.0)); pos.y += 0.05; compress = 0.0
	_jump_held = false; _popped = true; events.append("jump")

func _take_off() -> void:
	grounded = false; air_time = 0.0; takeoff = pos; spin = 0.0; over = 0.0
	flip = 0.0; flip_way = 0; _flips = 0.0; _hold_flip = 0.0; _fresh = {}; grabs = {}; _grab_n = 0; spin_v = 0.0; meant = false; eta = _air_left(); big = eta > 0.85

## temps avant de toucher la neige, sur la trajectoire actuelle
func _air_left() -> float:
	var u := 0.1
	while u < 4.0:
		if _ground_soon(u): return u - 0.05
		u += 0.1
	return u

## figures : tout part d'un appui donné en l'air, jamais d'une touche déjà tenue au décollage
func _tricks(dt: float, inp: Dictionary, steer: float) -> void:
	eta -= dt
	if fmod(air_time, 0.05) < dt: eta = _air_left()
	big = big or air_time + eta > 0.95
	var f: float = inp.get("flip", 0.0)
	if absf(f) < 0.3: _fresh.f = true
	if not inp.jump: _fresh.j = true
	# --- salto : la vitesse se règle sur le temps de vol, pour finir debout si on part à temps
	var hold := absf(f) > 0.5 and _fresh.has("f")
	if flip_way == 0:
		_hold_flip = _hold_flip + dt if hold else 0.0
		if _hold_flip > 0.07 and Vector2(vel.x, vel.z).length() > 7.0 and eta > (0.45 if _popped else 0.8): flip_way = 1 if f > 0.0 else -1; _hold_flip = 0.0; events.append("trick")
	if flip_way != 0:
		var a := absf(flip); var left := TAU - a; var same := hold and signf(f) == float(flip_way)
		var need := left / maxf(0.12, eta - 0.16)
		var w := clampf(need, 5.4, 8.8)
		if not same:
			if a < 0.9: w = -7.0                                             # simple tape : il revient, rien de grave
			else: w = clampf(need, 3.2, 6.2)                                 # touche lâchée : il s'ouvre et tourne moins vite
		w *= lerpf(0.45, 1.0, smoothstep(0.0, 0.6, a))                     # il se lance, puis se groupe
		var a2 := maxf(0.0, a + w * dt)
		if a2 >= TAU:
			_flips += TAU * flip_way
			if same and eta > 0.80: a2 -= TAU; events.append("trick")        # encore de la hauteur et touche tenue : un deuxième
			else: a2 = 0.0; flip_way = 0; _fresh.erase("f")
		elif a2 == 0.0 and not same: flip_way = 0
		flip = a2 * (flip_way if flip_way != 0 else 1)
	# --- grab : Espace, tant qu'il est tenu ; chaque nouvel appui change de grab
	var want: bool = inp.jump and _fresh.has("j") and eta > 0.22 and (big or eta > 0.45)
	if want and grab <= 0.02:
		grab_kind = _grab_n % 4 if flip_way == 0 else [1, 0][_grab_n % 2]
		if absf(spin_v) > 2.0 and flip_way == 0: grab_kind = [1, 2, 0][_grab_n % 3]
		_grab_n += 1; grab = 0.03; events.append("grab")
	grab = move_toward(grab, 1.0 if want else 0.0, dt * (6.5 if want else 7.5))
	if grab > 0.6: grabs[grab_kind] = grabs.get(grab_kind, 0.0) + dt

## rotation à plat : on se lance, on garde l'élan, et touche lâchée on finit au demi-tour le plus logique
func _spin(dt: float, steer: float) -> float:
	var off := wrapf(atan2(vel.x, vel.z) - yaw, -PI, PI)
	if absf(off) > PI / 2.0: off = wrapf(off - PI, -PI, PI)
	var goal := 0.0
	if absf(steer) < 0.12: _fresh.s = true
	meant = meant or (big and absf(steer) >= 0.12 and (_popped or _fresh.has("s")))      # rotation voulue : saut préparé, ou flèche appuyée en l'air
	if absf(steer) >= 0.12:
		goal = -steer * minf(7.6 if meant else 4.4, 1.8 + (10.0 if meant else 4.0) * air_time)
		if air_time > 0.3 and eta < 0.42 and (not meant or absf(off) < 0.30): goal = clampf(off * 14.0, -6.5, 6.5)      # presque dans l'axe : on finit
	else:
		var go := off
		if meant and absf(spin) > 0.6 and absf(spin_v) > 1.0 and signf(off) != signf(spin_v):
			var on := off + PI * signf(spin_v)                       # prochain demi-tour dans le même sens
			if absf(on) < 2.2 and eta > 0.18: go = on
		goal = clampf(go * 9.0, -6.5, 6.5)
	spin_v = move_toward(spin_v, goal, dt * (34.0 if absf(steer) >= 0.12 else 60.0))
	return spin_v * dt

const GRABS := ["Safety", "Mute", "Tail", "Truck Driver"]
## nom et points de la figure qui vient de se poser
func trick() -> Dictionary:
	var deg := roundi(absf(spin) / PI) * 180; var fl := roundi(absf(_flips) / TAU); var name := ""; var pts := 0
	if fl > 0:
		name = ("" if fl == 1 else ("Double " if fl == 2 else "Triple ")) + ("Frontflip" if _flips > 0.0 else "Backflip"); pts += 600 * fl + 400 * (fl - 1)
		if deg >= 360: name = ("" if fl == 1 else ("Double " if fl == 2 else "Triple ")) + "Cork %d" % deg
	elif deg > 0: name = str(deg)
	if deg > 0: pts += deg + maxi(0, deg - 360) / 2
	if fl > 0 and deg == 180: name += " 180"
	var g := []
	for k in grabs:
		if grabs[k] > 0.12: g.append(GRABS[k]); pts += 100 + int(minf(grabs[k], 1.2) * 200.0)
	if not g.is_empty(): name += (" " if name != "" else "") + " + ".join(PackedStringArray(g))
	return {"name": name, "pts": pts, "deg": deg, "flips": fl}

func _collide(dt: float) -> void:
	var lim := hf.half - EDGE
	if hf.reach(pos.x, pos.z) > lim:
		pos.x = clampf(pos.x, hf.cx - lim, hf.cx + lim); pos.z = clampf(pos.z, hf.cz - lim, hf.cz + lim)
		vel *= 0.3; events.append("edge")
		pos.y = hf.height(pos.x, pos.z)
	if station != null: station.props.touch(self, dt)
	if crash_t > 0.0 or _free > 0.0: return
	# sapin : le tronc arrête, les branches basses freinent et secouent
	var tr := forest.nearest(pos.x, pos.z, 4.0)
	if near_i >= 0 and tr.i != near_i:                 # passé : frôlé sans choc, à bonne allure
		if grounded and near_d < 1.5 and near_d > 0.0 and speed() > 8.0: events.append("near")
		near_i = -1
	if tr.i >= 0:
		var h: float = forest.hs[tr.i]; var g := hf.height(pos.x, pos.z)
		var o := Vector2(pos.x - forest.xs[tr.i], pos.z - forest.zs[tr.i]); var l := maxf(0.001, o.length())
		if tr.i != near_i: near_i = tr.i; near_d = 9.0
		near_d = minf(near_d, l - tr.rad)
		if l < tr.rad and pos.y < g + h * 0.9:
			var c := -(vel.x * o.x + vel.z * o.y) / l
			if c > 1.5: forest.shake(tr.i, -o / l, minf(1.0, c / 14.0)); shaken = tr.i; events.append("tree")
			_impact(o / l, tr.rad - l, "Sapin !")
		elif l < maxf(tr.rad + 0.3, minf(2.8, h * 0.27) * (1.0 - clampf((pos.y - g) / h, 0.0, 1.0))) and speed() > 2.0:
			vel -= Vector3(vel.x, 0, vel.z) * 1.1 * dt
			if _branch <= 0.0: _branch = 0.5; events.append("branch"); forest.shake(tr.i, Vector2(vel.x, vel.z).normalized(), minf(0.4, speed() / 40.0)); shaken = tr.i
			if speed() > 9.0: wobble = maxf(wobble, 0.35)
	if crash_t > 0.0: return
	if rocks != null:
		# deux boules, genoux et buste ; une face presque plate est un sol (voir _h), pas un mur
		for up in [0.68, 1.25]:
			var e := rocks.probe(pos + Vector3(0, up, 0), 0.3)
			var m := e.length(); var f := Vector2(e.x, e.z)
			if m < 0.001: continue
			if f.length() < 0.55 * m:
				if e.y > 0.0: pos.y += minf(m, 0.12); vel.y = maxf(vel.y, 0.0)       # tombé dans un creux entre deux blocs : on remonte dessus
				continue
			_impact(f.normalized(), m * m / f.length(), "Rocher !", false, f.length() / m); break
	if crash_t > 0.0: return
	if solids != null:
		var h := solids.wall(Vector2(pos.x, pos.z), 0.35, pos.y + 0.3, pos.y + 1.7)
		if h.size() > 0: _impact(h[1], Vector2(pos.x, pos.z).distance_to(h[0]), h[2], h.size() > 3 and h[3])

## choc contre un obstacle fixe : n = direction qui en éloigne. Seule compte la vitesse à laquelle on fonce DEDANS.
func _impact(n: Vector2, depth: float, msg: String, soft := false, facing := 1.0) -> void:
	var u := Vector3(n.x, 0, n.y)
	pos += u * (depth if depth < 0.6 else 0.10)
	if grounded: pos.y = maxf(hf.height(pos.x, pos.z), pos.y - 0.15)
	var c := -vel.dot(u)
	if c <= 0.0: return
	var before := vel
	vel += u * c * 1.08                                   # la part de vitesse dirigée vers l'obstacle est perdue, le reste continue
	c *= facing                                             # une face inclinée dévie plus qu'elle n'arrête
	if c > (9.5 if soft else 6.5) and safe <= 0.0: _crash(msg, before * 0.92); return
	vel *= 1.0 - minf(0.35, c * 0.05)
	if c > 1.8: _stagger(c / 6.5); events.append("bump")

## choc avec un autre skieur : c'est l'élan échangé qui décide ; dv = ce qu'il nous donne
func bumped(dv: Vector3) -> void:
	if crash_t > 0.0: return
	var k := dv.length()
	if k > 5.5 and safe <= 0.0: _crash("Collision !", vel + dv * 0.7, dv * 0.6); return
	vel += dv
	if k > 0.5: _stagger(0.3 + k / 5.0)
