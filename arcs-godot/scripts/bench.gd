## Test de fluidité : le skieur descend seul à cinq endroits, synchro verticale coupée ; affiche les images par seconde, les à-coups et le temps de la carte graphique.
class_name Bench
extends Node

signal finished(text: String)
const PLACES := [["Sommet de la Cachette", 377.0, 807.0, -1.75], ["Poudreuse", 690.0, 390.0, -1.0], ["Forêt", -397.0, 440.0, 3.14], ["Forêt dense", 154.0, -1345.0, 0.0], ["Station", -560.0, -560.0, -2.6]]
const WARM := 1.5
const LAST := 6.0
var on := false
var core: HeightField
var skier: Skier
var depart: Callable
var place := 0
var _t := 0.0
var _prev := 0
var _frames := PackedFloat32Array()
var _gpu := 0.0
var _cpu := 0.0
var _rows := []
var _vsync := DisplayServer.VSYNC_ENABLED

func start() -> void:
	_vsync = DisplayServer.window_get_vsync_mode(); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	on = true; _rows = []; place = -1; _next()

func stop() -> void:
	if not on: return
	on = false; DisplayServer.window_set_vsync_mode(_vsync); RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)

func _next() -> void:
	place += 1; _t = 0.0; _prev = 0; _frames = PackedFloat32Array(); _gpu = 0.0; _cpu = 0.0
	if place < PLACES.size(): depart.call(Vector3(PLACES[place][1], 0, PLACES[place][2]), PLACES[place][3]); return
	stop(); finished.emit(report())

func label() -> String: return "Test de fluidité  %d / %d · %s        Échap : arrêter" % [place + 1, PLACES.size(), PLACES[place][0]] if on else ""

## pilote : suit la pente en virages réguliers
func input() -> Dictionary:
	var n := core.normal(skier.pos.x, skier.pos.z, 6.0); var err := wrapf(skier.yaw - atan2(n.x, n.z), -PI, PI)
	return {"steer": clampf((err - 0.6 * signf(sin(_t * TAU / 2.8))) * 1.6, -0.8, 0.8), "tuck": 0.0, "push": 1.0 if skier.speed() < 6.0 else 0.0, "brake": 0.0, "jump": false, "flip": 0.0}

func _process(_dt: float) -> void:
	if not on: return
	var now := Time.get_ticks_usec(); var d := (now - _prev) / 1000.0; var first := _prev == 0; _prev = now
	if first: return
	_t += d / 1000.0
	if _t < WARM: return
	var vp := get_viewport().get_viewport_rid()
	_frames.append(d); _gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp); _cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	if _t >= WARM + LAST: _rows.append(measure(PLACES[place][0], _frames, _gpu / _frames.size(), _cpu / _frames.size())); _next()

## moyenne, et moyenne du centième le plus lent (« 1 % bas »)
static func measure(name: String, ms: PackedFloat32Array, gpu: float, cpu: float) -> Dictionary:
	var s := ms.duplicate(); s.sort(); var sum := 0.0
	for v in s: sum += v
	var n := maxi(1, s.size() / 100); var worst := 0.0
	for i in n: worst += s[s.size() - 1 - i]
	return {"name": name, "fps": 1000.0 * s.size() / sum, "low": 1000.0 * n / worst, "max": s[s.size() - 1], "gpu": gpu, "cpu": cpu}

func report() -> String:
	var w := get_window().size; var t := "%s · %d × %d\n" % [RenderingServer.get_video_adapter_name(), w.x, w.y]
	for r in _rows: t += "\n%s : %d images/s, au pire %d\n   carte %.1f ms · processeur %.1f ms · pic %.0f ms\n" % [r.name, r.fps, r.low, r.gpu, r.cpu, r.max]
	return t
