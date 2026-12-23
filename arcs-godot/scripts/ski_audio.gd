## Son de la montagne, à partir de vraies prises (tools/sons_src, tools/make_sounds.py).
## Boucles dosées selon la neige, la vitesse, la carre et le lieu ; chocs en plusieurs versions, jamais deux fois la même de suite ;
## oiseaux, cloches et autres skieurs placés dans l'espace. N : couper / remettre le son.
class_name SkiAudio
extends Node

const LOOPS := ["glide", "carve", "scrape", "powder", "rockslide", "wind", "wind_air", "ambience", "trees_wind", "lift", "rail"]
const SHOTS := {"land": 6, "crash": 5, "tree": 4, "branch": 5, "rock": 4, "wood": 4, "metal": 4, "flex": 4, "net": 3, "pole": 6, "jump": 3, "whoosh": 3}      # nombre de versions
const PLAIN := ["beep", "go", "gate", "miss", "medal", "star", "find"]
var loops := {}
var gains := {}
var shots := {}
var muted := false
var slow := 1.0                  # vitesse du temps : au ralenti, le vent descend et s'étouffe
var _sl := 1.0
var _last := {}
var _when := {}                   # dernier instant joué, pour ne pas doubler un même choc
var _pool: Array[AudioStreamPlayer] = []
var _far: AudioStreamPlayer3D          # oiseau ou cloches, au loin
var _other: AudioStreamPlayer3D        # skis du skieur le plus proche
var _wild := 6.0
var _t := 0.0
var _trees := 0.0
var _trees_goal := 0.0
var _scan := 0.0
var _far_bird := []
var _bells: AudioStream
var _low: AudioEffectLowPassFilter
var _open: AudioEffectLowPassFilter      # la glisse et le vent s'éclaircissent avec la vitesse

func _ready() -> void:
	# chocs : un peu de l'espace autour ; tout passe par un filtre qui étouffe pendant la pause
	if AudioServer.get_bus_index("Montagne") < 0:
		AudioServer.add_bus(); var b := AudioServer.bus_count - 1; AudioServer.set_bus_name(b, "Montagne")
		var lp := AudioEffectLowPassFilter.new(); lp.cutoff_hz = 20000.0; AudioServer.add_bus_effect(b, lp)
		var li := AudioEffectHardLimiter.new(); li.ceiling_db = -0.5; AudioServer.add_bus_effect(b, li)
		AudioServer.add_bus(); var c := AudioServer.bus_count - 1; AudioServer.set_bus_name(c, "Chocs"); AudioServer.set_bus_send(c, "Montagne")
		var rv := AudioEffectReverb.new(); rv.room_size = 0.75; rv.damping = 0.7; rv.spread = 1.0; rv.hipass = 0.25; rv.dry = 1.0; rv.wet = 0.07; rv.predelay_msec = 120.0; AudioServer.add_bus_effect(c, rv)
		AudioServer.add_bus(); var d := AudioServer.bus_count - 1; AudioServer.set_bus_name(d, "Glisse"); AudioServer.set_bus_send(d, "Montagne")
		var op := AudioEffectLowPassFilter.new(); op.cutoff_hz = 1500.0; op.resonance = 0.3; op.db = AudioEffectFilter.FILTER_12DB; AudioServer.add_bus_effect(d, op)
		var so := AudioEffectLowPassFilter.new(); so.cutoff_hz = 5500.0; so.resonance = 0.3; AudioServer.add_bus_effect(c, so)      # chocs arrondis, sans claquement
	_low = AudioServer.get_bus_effect(AudioServer.get_bus_index("Montagne"), 0)
	_open = AudioServer.get_bus_effect(AudioServer.get_bus_index("Glisse"), 0)
	for n in LOOPS:
		var p := AudioStreamPlayer.new(); p.stream = _loop(n); p.volume_db = -80.0; p.bus = "Montagne" if n in ["ambience", "trees_wind", "lift"] else "Glisse"; add_child(p)
		p.play(randf() * p.stream.get_length() * 0.9); loops[n] = p; gains[n] = 0.0
	for n in SHOTS:
		var v := []
		for i in SHOTS[n]: v.append(load("res://sounds/%s_%d.wav" % [n, i]))
		shots[n] = v; _last[n] = -1
	for n in PLAIN: shots[n] = [load("res://sounds/%s.wav" % n)]; _last[n] = -1
	for i in 10:
		var p := AudioStreamPlayer.new(); add_child(p); _pool.append(p)
	for i in 4: _far_bird.append(load("res://sounds/bird_%d.wav" % i))
	_bells = load("res://sounds/bells_0.wav")
	_far = AudioStreamPlayer3D.new(); _far.bus = "Montagne"; _far.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED; _far.panning_strength = 0.8; add_child(_far)
	_other = AudioStreamPlayer3D.new(); _other.bus = "Montagne"; _other.stream = _loop("carve"); _other.unit_size = 5.0; _other.max_distance = 45.0; _other.volume_db = -80.0; _other.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP; add_child(_other); _other.play()

func _loop(n: String) -> AudioStreamWAV:
	var st: AudioStreamWAV = load("res://sounds/%s.wav" % n)
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD; st.loop_begin = 0; st.loop_end = roundi(st.get_length() * st.mix_rate)
	return st

## bruit ponctuel : vol = force du choc (0..1) ; un petit choc est aussi plus sourd et plus court à l'oreille
func play(n: String, vol := 1.0, pitch := 1.0) -> void:
	if muted or not shots.has(n): return
	if not n in PLAIN and _t - float(_when.get(n, -1.0)) < 0.12: return
	_when[n] = _t
	var v: Array = shots[n]; var i := randi() % v.size()
	if v.size() > 1 and i == _last[n]: i = (i + 1) % v.size()
	_last[n] = i
	var p: AudioStreamPlayer = _pool[0]
	for q in _pool:
		if not q.playing: p = q; break
		if q.get_playback_position() > p.get_playback_position(): p = q      # tout est pris : le plus ancien laisse sa place
	var plain := n in PLAIN
	p.stream = v[i]; p.bus = "Master" if plain else "Chocs"
	p.volume_db = linear_to_db(maxf(vol, 0.001)) - (0.0 if plain else 4.0); p.pitch_scale = pitch * (1.0 if plain else randf_range(0.94, 1.06)); p.play()

## bruit d'une chute, selon ce qu'on a heurté
func crash(what: String, force: float) -> void:
	var f := 0.35 + 0.6 * force; play("crash", f)
	if what.begins_with("Sapin"): play("tree", 0.6 + 0.4 * force)
	elif what.begins_with("Rocher") or what.contains("roche"): play("rock", 0.5 + 0.5 * force)
	elif what.begins_with("Pylône") or what.begins_with("Barrière"): play("metal", 0.5 + 0.5 * force)
	elif what.begins_with("Bâtiment") or what.begins_with("Cabane") or what.begins_with("Gare") or what.begins_with("Arche"): play("wood", 0.5 + 0.5 * force)
	elif what.begins_with("Filet"): play("net", 0.9)

func toggle_mute() -> void:
	muted = not muted
	if muted:
		for p in _pool: p.stop()
		_far.stop()

## appelé à chaque image
func update(dt: float, s: Skier, frozen: bool, lift: float, crowd: Array, cam: Vector3) -> void:
	_t += dt
	var speed := s.speed(); var g := s.grounded and s.crash_t <= 0.0 and not frozen; var on := s.on_piste; var rock := s.on_rock > 0
	var v8 := clampf(speed / 8.0, 0.0, 1.0); var fast := clampf(speed / 28.0, 0.0, 1.0)
	var cres := 0.10 + 0.90 * pow(clampf(speed / 31.0, 0.0, 1.0), 1.25)      # crescendo : la glisse grandit régulièrement jusqu'à 110 km/h
	_open.cutoff_hz = lerpf(_open.cutoff_hz, 1100.0 + 5200.0 * pow(clampf(speed / 31.0, 0.0, 1.0), 1.4), minf(1.0, dt * 4.0))
	_scan -= dt
	if _scan <= 0.0:                      # épicéas autour : leur souffle, et un vent un peu coupé
		_scan = 0.4; var k := 0
		for a in 6: if s.forest.nearest(s.pos.x + cos(a * 1.05) * 9.0, s.pos.z + sin(a * 1.05) * 9.0, 7.0).i >= 0: k += 1
		_trees_goal = k / 6.0
	_trees = move_toward(_trees, _trees_goal, dt * 0.8)
	var bump := clampf(absf(s.compress), 0.0, 1.0) * 0.5 + s.mogul * 0.35 * smoothstep(0.1, 0.6, s.hf.bump(s.pos.x, s.pos.z))      # la semelle appuie : la neige répond
	var edge := clampf(s.carve * 1.4, 0.0, 1.0); var skid := clampf(maxf(s.skid, s.brake), 0.0, 1.0)
	var target := {
		"glide": (v8 * cres * 0.9 * on * (1.0 - 0.6 * maxf(edge, skid)) * (1.0 + bump)) if g and not rock else 0.0,
		"carve": (edge * v8 * (0.45 + 0.55 * on) * cres * (0.95 + bump)) if g and not rock else 0.0,
		"scrape": (skid * (0.35 + 0.65 * on) * 1.1 * pow(clampf(speed / 27.0, 0.0, 1.0), 1.15)) if g and not rock else 0.0,      # le freinage s'éteint avec la vitesse
		"powder": ((1.0 - on) * clampf(speed / 7.0, 0.0, 1.0) * (0.2 + 0.8 * cres) * (0.6 + 0.35 * maxf(edge, skid) + bump)) if g and not rock else 0.0,
		"rail": (0.30 + 0.45 * fast) * v8 * (0.75 + 0.25 * absf(sin(s.rail_side))) if s.riding and not frozen else 0.0,
		"rockslide": (0.3 + 0.5 * fast) * v8 if g and rock else 0.0,
		"wind": 0.0 if frozen else pow(clampf(speed / 31.0, 0.0, 1.0), 1.9) * (0.75 if s.grounded else 0.9) * (1.0 - 0.25 * _trees) + 0.13 * smoothstep(2550.0, 3150.0, s.pos.y) * (0.75 + 0.25 * sin(_t * 0.7) * sin(_t * 0.31)),      # là-haut, il souffle même à l'arrêt
		"wind_air": 0.0 if frozen else pow(clampf((speed - 9.0) / 24.0, 0.0, 1.0), 1.8) * 0.4,
		"lift": 0.0 if frozen else 0.5 * pow(1.0 - smoothstep(6.0, 80.0, lift), 1.6),
		"ambience": (0.4 if frozen else 0.42) * (1.0 - 0.5 * fast),
		"trees_wind": _trees * 0.6 * (1.0 - 0.4 * fast),
	}
	for n in LOOPS:
		var slow: bool = n in ["ambience", "lift", "trees_wind"]
		var tg: float = target[n]
		gains[n] += (tg - gains[n]) * minf(1.0, dt * (1.5 if slow else (8.0 if tg > gains[n] else 7.0)))      # tout entre et sort en fondu
		var p: AudioStreamPlayer = loops[n]; var silent: bool = muted or gains[n] < 0.002
		p.volume_db = -80.0 if silent else linear_to_db(gains[n])
		if p.stream_paused != silent: p.stream_paused = silent
	loops["rail"].pitch_scale = (0.80 + clampf(speed / 40.0, 0.0, 0.5)) * (1.0 if s.rail.is_empty() or not s.rail.box else 0.72)
	loops["glide"].pitch_scale = 0.75 + clampf(speed / 45.0, 0.0, 0.65)
	loops["carve"].pitch_scale = 0.72 + clampf(speed / 50.0, 0.0, 0.5)
	loops["scrape"].pitch_scale = 0.70 + clampf(speed / 40.0, 0.0, 0.5)
	loops["powder"].pitch_scale = 0.85 + clampf(speed / 60.0, 0.0, 0.35)
	_sl = lerpf(_sl, slow, minf(1.0, dt / maxf(slow, 0.2) * 8.0)); var low := lerpf(0.62, 1.0, clampf((_sl - 0.36) / 0.64, 0.0, 1.0))
	loops["wind"].pitch_scale = (0.8 + clampf(speed / 60.0, 0.0, 0.5)) * low
	loops["wind_air"].pitch_scale = (0.85 + clampf(speed / 70.0, 0.0, 0.45)) * low
	_low.cutoff_hz = lerpf(_low.cutoff_hz, 1800.0 if frozen else (20000.0 if low > 0.97 else 5200.0 * low), minf(1.0, dt * 6.0))
	# le skieur le plus proche : on l'entend passer
	var best := 40.0; var w = null
	for q in crowd:
		var d: float = (q.pos as Vector3).distance_to(cam)
		if d < best and q.pos != Vector3.ZERO: best = d; w = q
	if w != null: _other.global_position = _other.global_position.lerp(w.pos, minf(1.0, dt * 12.0)) if _other.global_position.distance_to(w.pos) < 6.0 else w.pos
	var ov: float = 0.0 if w == null or frozen or muted else clampf((w.vel as Vector3).length() / 10.0, 0.0, 1.0) * 0.8
	_other.volume_db = linear_to_db(maxf(ov, 0.0001)); _other.stream_paused = ov < 0.01
	# de loin en loin, une corneille ; les cloches du village quand on est bas
	_wild -= dt
	if _wild <= 0.0 and not frozen:
		_wild = randf_range(14.0, 38.0)
		if not muted and not _far.playing:
			var bell := s.pos.y < 1850.0 and randf() < 0.3; var a := randf() * TAU
			_far.stream = _bells if bell else _far_bird.pick_random(); _far.position = cam + Vector3(cos(a) * 40.0, 15.0, sin(a) * 40.0)
			_far.volume_db = linear_to_db(randf_range(0.10, 0.22) * (0.7 if bell else 1.0)); _far.pitch_scale = 1.0 if bell else randf_range(0.93, 1.08); _far.play()
