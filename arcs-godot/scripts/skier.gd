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
var jolt_free := 1.2            # petits gradins amortis par les genoux (m/s)
var jolt_max := 7.0
var _jolt := 0.0                # chocs récents contre une face de rocher
var shaken := -1                # dernier sapin secoué
var over := 0.0               # braquage forcé trop longtemps à haute vitesse : la carre dérape
var takeoff := Vector3.ZERO
var spin := 0.0
var jump_info := {}           # dernier saut : durée, longueur, rotation
var _stuck := 0.0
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

## chute : le corps part avec l'élan qu'il avait (v), plus une poussée en haut (buste) ou en bas (skis arrêtés net)
func _crash(msg: String, v := Vector3.INF, high := Vector3.ZERO, low := Vector3.ZERO) -> void:
	_jolt = 0.0
	if crash_t > 0.0: return
	if v == Vector3.INF: v = vel
	crash_t = RISE; crash_msg = msg; wobble = 0.0; rising = false; _skip = false
	var f := Vector3(sin(yaw), 0, cos(yaw)); f = (f - normal * f.dot(normal)).normalized()
	force = clampf((v.length() + high.length() + low.length()) / 22.0, 0.25, 1.0)
	doll = Ragdoll.new(hf, pos, Basis(normal.cross(f), normal, f) * Basis(Vector3.BACK, -lean * 0.8), v)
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
	push += ((1.0 if inp.push > 0.0 and speed() < 11.0 else 0.0) - push) * minf(1.0, dt * 5.0)

	wobble = maxf(0.0, wobble - dt / 0.9)
	safe = maxf(0.0, safe - dt)
	if crash_t > 0.0: _fall(dt, inp); return

	var on_p := mask.piste(pos.x, pos.z)
	on_piste = on_p
	var steer: float = inp.steer * (1.0 - 0.35 * wobble)

	if grounded:
		var n := _n()
		normal = n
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
		var grip := (1.25 + 0.35 * abs_s) * (1.0 - 0.3 * powder) * (1.0 - 0.65 * brake) * N
		var yaw_rate := -steer * (absf(vf) / R)
		# virage limité par l'adhérence : à grande vitesse le rayon s'élargit, pas de chute pour un coup de direction
		if absf(vf) > 1.0:
			# les carres doivent fournir le virage ET retenir la gravité de côté : |a_virage - g_côté| <= adhérence
			var lim := grip * (0.95 + 0.6 * brake) * (1.0 + 0.12 * over)
			var g_side := -G * SLOPE_BOOST * l.y
			yaw_rate = clampf(yaw_rate * vf, minf(g_side - lim, 0.0), maxf(g_side + lim, 0.0)) / vf
		yaw_rate += -steer * 1.9 * maxf(0.0, 1.0 - sp / 9.0)     # pivot à basse vitesse
		yaw_rate += -steer * brake * 1.2                          # dérapage piloté
		yaw += yaw_rate * dt
		# doser : un appui à fond et prolongé à plus de 55 km/h fait déraper (vitesse perdue, jamais de chute)
		over = move_toward(over, smoothstep(0.72, 1.0, abs_s) * smoothstep(14.0, 21.0, sp), dt / (0.8 if abs_s > 0.7 else 0.3))
		var a := (Vector3(0, -G, 0) + n * (G * n.y)) * SLOPE_BOOST
		var a_lat := -vl * 9.0
		var sk := 0.0
		if absf(a_lat) > grip:
			sk = minf(1.0, (absf(a_lat) - grip) / (grip + 1.0))
			a_lat = signf(a_lat) * grip
		sk = maxf(sk, 0.5 * over)
		a += l * a_lat
		var flat := 1.0 - smoothstep(0.004, 0.012, 1.0 - n.y)        # replat : la glisse se maintient mieux
		var mu := 0.022 * (1.0 - 0.45 * flat) + 0.03 * powder + 0.15 * brake + 0.12 * sk + (0.28 if on_rock == 1 or on_rock == 3 else 0.0)      # les semelles raclent sur la roche
		var mg := mogul * smoothstep(0.03, 0.3, hf.bump(pos.x, pos.z))
		var cda := 0.55 - 0.3 * tuck + 0.25 * brake
		var drag := mu * N + (0.5 * 1.2 * cda / 42.0) * sp * sp + powder * (0.01 * sp * sp + 0.25 * sp) * (1.0 - mogul) + mg * 0.011 * sp * sp      # chaque bosse avalée coûte de l'élan
		if sp > 0.01:
			a -= vel * (minf(drag, sp / dt) / sp)
		if inp.push > 0.0 and sp < 11.0:
			# presque à l'arrêt : montée en canard, pour toujours pouvoir ressortir d'un creux
			a += d * ((4.2 * (1.0 - sp / 11.0) + 3.0 * maxf(0.0, 1.0 - sp / 2.0)) * inp.push)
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
		var tw := -steer * minf(4.4, 1.8 + 4.0 * air_time) * dt
		if absf(steer) < 0.12:         # mains libres : les skis reviennent dans l'axe du vol (en avant ou en arrière)
			var off := wrapf(atan2(vel.x, vel.z) - yaw, -PI, PI)
			if absf(off) > PI / 2.0: off = wrapf(off - PI, -PI, PI)
			tw = clampf(off, -4.0 * dt, 4.0 * dt)
		if air_time > 0.3 and (absf(steer) < 0.12 or air_time < 0.7) and _ground_soon(0.45):         # réception proche : on finit la rotation dans l'axe ; sur un vrai saut, il faut lâcher la flèche à temps
			var o2 := wrapf(atan2(vel.x, vel.z) - yaw, -PI, PI)
			if absf(o2) > PI / 2.0: o2 = wrapf(o2 - PI, -PI, PI)
			tw = clampf(o2, -6.0 * dt, 6.0 * dt)
		if inp.jump and not _popped and not _need_release and air_time < 0.15: _pop(normal); _need_release = true
		yaw += tw; spin += tw
		air_time += dt
		pos += vel * dt
		lean *= exp(-dt * 3.0)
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
			if impact > (10.0 if hard else 15.0) or (hs > 9.0 and align < 0.35 and air_time > 1.0):
				var f := vel; _crash(("Atterri sur la roche" if hard else "Réception trop violente") if impact > (10.0 if hard else 15.0) else "Réception de travers", f + n * minf(2.5, impact * 0.15), f * 0.05, -f * 0.25)
			else:
				var clean := align > 0.94
				vel *= 1.0 - minf(0.25, impact * 0.015) * (0.3 if clean else 1.0)
				if clean: vel = vel.normalized() * maxf(vel.length(), hs * 0.985)      # réception dans l'axe : l'élan est gardé
				if air_time > 0.7:
					jump_info = {"t": air_time, "d": Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length(), "spin": absf(spin), "clean": clean}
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
	if grounded and crash_t <= 0.0 and vel.dot(dd) < -1.0:
		var tg := atan2(vel.x, vel.z)
		var dy := wrapf(tg - yaw, -PI, PI)
		yaw += signf(dy) * minf(absf(dy), dt * 4.0)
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
	compress += (0.0 - compress) * minf(1.0, dt * 4.0)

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

func _collide(dt: float) -> void:
	var lim := hf.half - EDGE
	if absf(pos.x) > lim or absf(pos.z) > lim:
		pos.x = clampf(pos.x, -lim, lim); pos.z = clampf(pos.z, -lim, lim)
		vel *= 0.3; events.append("edge")
		pos.y = hf.height(pos.x, pos.z)
	if station != null: station.props.touch(self, dt)
	if crash_t > 0.0 or _free > 0.0: return
	# sapin : le tronc arrête, les branches basses freinent et secouent
	var tr := forest.nearest(pos.x, pos.z, 4.0)
	if tr.i >= 0:
		var h: float = forest.hs[tr.i]; var g := hf.height(pos.x, pos.z)
		var o := Vector2(pos.x - forest.xs[tr.i], pos.z - forest.zs[tr.i]); var l := maxf(0.001, o.length())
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
