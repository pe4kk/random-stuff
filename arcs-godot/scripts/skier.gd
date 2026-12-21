## Physique de glisse (portée du jeu web) : carving limité par l'adhérence, dérapage, frottements,
## schuss, chasse-neige, sauts, chutes, collisions avec les sapins. Pas fixe de 1/120 s.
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
var tumble := Vector3.ZERO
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

func speed() -> float:
	return vel.length()

func place(x: float, z: float, y_aw: float) -> void:
	pos = Vector3(x, hf.height(x, z), z)
	vel = Vector3.ZERO
	yaw = y_aw
	grounded = true
	crash_t = 0.0
	tumble = Vector3.ZERO
	lean = 0.0; skid = 0.0; compress = 0.0
	_edge_loss = 0.0; _jump_held = false; over = 0.0; _stuck = 0.0; _free = 0.0; spin = 0.0; _need_release = false

func _crash(msg: String) -> void:
	if crash_t > 0.0: return
	crash_t = 1.7
	crash_msg = msg
	events.append("crash")

## inp : steer (-1 gauche … 1 droite), tuck, brake, push (0..1), jump (bool)
func step(dt: float, inp: Dictionary) -> void:
	t += dt
	plant = minf(1.0, plant + dt / 0.45)
	tuck += (inp.tuck - tuck) * minf(1.0, dt * 6.0)
	brake += (inp.brake - brake) * minf(1.0, dt * 8.0)
	push += ((1.0 if inp.push > 0.0 and speed() < 11.0 else 0.0) - push) * minf(1.0, dt * 5.0)

	if crash_t > 0.0:
		crash_t -= dt
		normal = hf.normal(pos.x, pos.z)
		var a := Vector3(0, -G, 0) + normal * (G * normal.y)
		vel += a * dt * 0.4
		vel *= exp(-dt * 2.5)
		vel -= normal * vel.dot(normal)
		pos += vel * dt
		pos.y = hf.height(pos.x, pos.z)
		_collide(true)
		var sp := speed()
		tumble.x += dt * sp * 1.2; tumble.z += dt * sp * 0.7
		if crash_t <= 0.0:
			tumble = Vector3.ZERO
			if sp > 0.3: yaw = atan2(vel.x, vel.z)
			vel *= 0.2
			grounded = true
		skid = minf(1.0, sp / 8.0); carve = 0.0
		return

	var on_p := mask.piste(pos.x, pos.z)
	on_piste = on_p
	var steer: float = inp.steer

	if grounded:
		var n := hf.normal(pos.x, pos.z)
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
		var mu := 0.022 * (1.0 - 0.45 * flat) + 0.03 * powder + 0.15 * brake + 0.12 * sk
		var cda := 0.55 - 0.3 * tuck + 0.25 * brake
		var drag := mu * N + (0.5 * 1.2 * cda / 42.0) * sp * sp + powder * (0.01 * sp * sp + 0.25 * sp)
		if sp > 0.01:
			a -= vel * (minf(drag, sp / dt) / sp)
		if inp.push > 0.0 and sp < 11.0:
			# presque à l'arrêt : montée en canard, pour toujours pouvoir ressortir d'un creux
			a += d * ((4.2 * (1.0 - sp / 11.0) + 3.0 * maxf(0.0, 1.0 - sp / 2.0)) * inp.push)
		if over > 0.02: a -= vel * (over * 2.6 / maxf(sp, 1.0))
		if brake > 0.05 and sp > 0.01:
			a -= vel * (minf(brake * 5.5, sp / dt) / sp)
		vel += a * dt
		vel -= n * vel.dot(n)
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
			_edge_loss = 0.0; _warned = false; _crash("Perte de carre !")
		var lat_acc := vf * yaw_rate
		var target_lean := clampf(atan2(lat_acc, G), -0.95, 0.95)
		lean += (target_lean - lean) * minf(1.0, dt * 8.0)
		pos += vel * dt
		var ty := hf.height(pos.x, pos.z)
		if sp > 8.0 and _lifts_off(sp):
			if _jump_held: _pop(n); _need_release = true        # Espace tenu sur la lèvre : l'impulsion part au bon moment
			_take_off()
		else:
			pos.y = ty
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
		if air_time > 0.3 and _ground_soon(0.45):         # réception proche : on finit la rotation dans l'axe
			var o2 := wrapf(atan2(vel.x, vel.z) - yaw, -PI, PI)
			if absf(o2) > PI / 2.0: o2 = wrapf(o2 - PI, -PI, PI)
			tw = clampf(o2, -6.0 * dt, 6.0 * dt)
		if inp.jump and not _popped and not _need_release and air_time < 0.15: _pop(normal); _need_release = true
		yaw += tw; spin += tw
		air_time += dt
		pos += vel * dt
		lean *= exp(-dt * 3.0)
		var ty := hf.height(pos.x, pos.z)
		if pos.y <= ty:
			var n := hf.normal(pos.x, pos.z)
			normal = n
			var vn := vel.dot(n)
			var impact := maxf(0.0, -vn)
			vel -= n * vn
			pos.y = ty
			grounded = true; _popped = false; _jump_held = false
			compress = -minf(1.0, impact / 9.0)
			var d := Vector3(sin(yaw), 0, cos(yaw))
			var hv := Vector3(vel.x, 0, vel.z)
			var hs := hv.length()
			var align := absf(d.dot(hv) / hs) if hs > 1.0 else 1.0
			if impact > 15.0 or (hs > 9.0 and align < 0.35 and air_time > 1.0):
				_crash("Réception trop violente" if impact > 15.0 else "Réception de travers")
			else:
				var clean := align > 0.94
				vel *= 1.0 - minf(0.25, impact * 0.015) * (0.3 if clean else 1.0)
				if clean: vel = vel.normalized() * maxf(vel.length(), hs * 0.985)      # réception dans l'axe : l'élan est gardé
				if air_time > 0.7:
					jump_info = {"t": air_time, "d": Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length(), "spin": absf(spin), "clean": clean}
					if clean: vel *= 1.03                   # petite récompense pour une réception dans l'axe
					events.append("jumped")
				if align < 0.65 and hs > 6.0: vel *= 0.72; over = 1.0; skid = 1.0        # presque de travers : gros dérapage, pas une chute
				if impact > 3.0: events.append("land")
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
	_collide(false)
	compress += (0.0 - compress) * minf(1.0, dt * 4.0)

## le sol fuit-il plus vite que la chute libre ? (bosse, rupture de pente, tremplin)
func _lifts_off(sp: float) -> bool:
	var h0 := hf.height(pos.x, pos.z)
	var b := 1.2 / sp
	var vy := maxf(vel.y, (h0 - hf.height(pos.x - vel.x * b, pos.z - vel.z * b)) / b)
	for u in [0.05, 0.11, 0.2]:
		if h0 + vy * u - 0.5 * G * u * u < hf.height(pos.x + vel.x * u, pos.z + vel.z * u) + 0.8 * u: return false
	vel.y = vy
	return true

func _ground_soon(u: float) -> bool:
	return pos.y + vel.y * u - 0.5 * G * u * u < hf.height(pos.x + vel.x * u, pos.z + vel.z * u)

func _pop(n: Vector3) -> void:
	vel += n * (3.0 + 3.4 * clampf(compress, 0.0, 1.0)); pos.y += 0.05; compress = 0.0
	_jump_held = false; _popped = true; events.append("jump")

func _take_off() -> void:
	grounded = false; air_time = 0.0; takeoff = pos; spin = 0.0; over = 0.0

func _collide(crashed: bool) -> void:
	var lim := hf.half - 40.0
	if absf(pos.x) > lim or absf(pos.z) > lim:
		pos.x = clampf(pos.x, -lim, lim); pos.z = clampf(pos.z, -lim, lim)
		vel *= 0.3
		pos.y = hf.height(pos.x, pos.z)
	if _free > 0.0: return
	_hit(forest, 2.0, "Sapin !", crashed)
	if rocks != null: _hit(rocks, 6.0, "Rocher !", crashed)
	if station != null:
		var h := station.hit(Vector2(pos.x, pos.z), 0.35)
		if h.size() > 0:
			var sp := speed()
			var n: Vector2 = h[1]
			var vn := vel.x * n.x + vel.z * n.y
			pos.x = h[0].x; pos.z = h[0].y
			if vn < 0.0: vel.x -= vn * n.x * 1.3; vel.z -= vn * n.y * 1.3      # on glisse le long du mur, on n'y reste jamais collé
			if not crashed and sp > 6.0 and vn < -3.0: _crash(h[2])
			if grounded: pos.y = hf.height(pos.x, pos.z)

func _hit(what, reach: float, msg: String, crashed: bool) -> void:
	var near: Dictionary = what.nearest(pos.x, pos.z, reach)
	if near.i >= 0:
		var h: float = what.hs[near.i]
		var r: float = near.rad
		if near.d < r and pos.y < hf.height(pos.x, pos.z) + h * 0.9:
			var ox: float = what.xs[near.i]
			var oz: float = what.zs[near.i]
			var dx := pos.x - ox
			var dz := pos.z - oz
			var l := maxf(0.001, sqrt(dx * dx + dz * dz))
			pos.x = ox + dx / l * r
			pos.z = oz + dz / l * r
			var sp := speed()
			var vn := (vel.x * dx + vel.z * dz) / l
			if vn < 0.0:
				vel.x -= vn * dx / l * 1.3; vel.z -= vn * dz / l * 1.3
			if not crashed and sp > 6.0 and vn < -3.0: _crash(msg)
			vel *= 0.985
