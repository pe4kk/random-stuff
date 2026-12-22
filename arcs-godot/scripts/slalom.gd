## Slalom géant chronométré sur Cachette : portes, pénalités, temps intermédiaires, médailles, fantôme du record.
class_name Slalom
extends Node3D

signal finished(result: Dictionary)
const SAVE := "user://slalom.json"
const PENALTY := 2.0
const MAX_MISSED := 3                   # au-delà, pas de médaille
const FINISH := 13.0                    # demi-largeur de la ligne d'arrivée
const WIDTH := 4.0                      # demi-largeur d'une porte
const MEDALS := [["OR", 88.0], ["ARGENT", 94.0], ["BRONZE", 105.0]]
var gates: Array = []                   # {c, d, col}
var save := true                        # faux pendant les essais automatiques
var state := "off"                      # off, count, run, done
var time := 0.0
var count := 0.0
var next := 0
var missed := 0
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var best := {}
var guide := {}                       # course d'exemple fournie avec le jeu : fantôme et écarts tant qu'il n'y a pas de record
var splits: Array = []
var split_msg := ""
var split_t := 0.0
var last_run := {}
var _rec: Array = []
var _ghost: MeshInstance3D
var _prev := Vector2.ZERO
var _beacon: MeshInstance3D            # chevron lumineux au-dessus de la prochaine porte
var sounds: Array[String] = []         # bruitages à jouer (lus par main.gd)
var bad := false                       # dernier message = faute
var _t := 0.0
var _count_i := 0
const GAPS := [40.0, 42.0, 36.0, 34.0, 44.0, 40.0, 40.0, 34.0, 38.0, 45.0]      # rythme : serré, puis large

func _init(features: Dictionary, hf: HeightField, st: Station, font: Font) -> void:
	var line := PackedVector2Array()
	for p in features["pistes"]:
		if p["name"] == "Cachette" and not p.get("area", false):
			for q in p["pts"]: line.append(Vector2(q[0], q[1]))
	var curve := Curve2D.new()
	for i in line.size():
		var t := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) / 6.0
		curve.add_point(line[i], -t, t)
	var total := curve.get_baked_length()
	var at := func(s: float) -> Vector2: return curve.sample_baked(clampf(s, 0.0, total))
	var dir := func(s: float) -> Vector2: return (at.call(s + 6.0) - at.call(s - 6.0)).normalized()
	var s0 := 25.0
	var a: Vector2 = at.call(s0)
	var d0: Vector2 = dir.call(s0)
	start_pos = Vector3(a.x, 0, a.y); start_yaw = atan2(d0.x, d0.y)
	var items := []
	var s := s0 + 55.0
	var k := 0
	while s < total - 70.0:
		var c: Vector2 = at.call(s)
		var d: Vector2 = dir.call(s)
		var side := Vector2(-d.y, d.x)
		c += side * (1.0 if k % 2 == 0 else -1.0) * minf(7.0, 2.5 + k * 1.5) * (0.5 if k == 8 else 0.68 if k == 28 else 1.0)      # les premières portes sont faciles
		# recalé vers l'axe si la porte sort de la piste damée
		for n in 6:
			if minf(st.mask.piste(c.x + side.x * 5.0, c.y + side.y * 5.0), st.mask.piste(c.x - side.x * 5.0, c.y - side.y * 5.0)) > 0.6: break
			c -= side * (1.4 if k % 2 == 0 else -1.4)
		var col := Color(0.72, 0.02, 0.03) if k % 2 == 0 else Color(0.02, 0.12, 0.70)
		gates.append({"c": c, "d": d, "col": col})
		for e in [-1.0, 1.0]:
			var q: Vector2 = c + side * WIDTH * e
			items.append([Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(q.x, hf.height(q.x, q.y), q.y)), col])
		s += GAPS[k % GAPS.size()]; k += 1
	st._many("Porte", items, 1400.0, self)
	var f: Vector2 = at.call(s + 6.0)
	var fd: Vector2 = dir.call(s + 6.0)
	gates.append({"c": f, "d": fd, "col": Color.WHITE, "finish": true})
	st._many("Depart", [[Transform3D(Basis(Vector3.UP, atan2(-d0.x, -d0.y)), Vector3(a.x + d0.x * 4.0, hf.height(a.x + d0.x * 4.0, a.y + d0.y * 4.0) - 0.15, a.y + d0.y * 4.0)), Color.BLUE]], 1500.0, self)
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES); Chrono.paint(tool, hf, [f, fd, FINISH], true)
	var pm := MeshInstance3D.new(); pm.mesh = tool.commit(); pm.material_override = st.mat; pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(pm)
	var fl := []
	for e in [-1.0, 1.0]: var q: Vector2 = f + Vector2(-fd.y, fd.x) * e * (FINISH + 0.8); fl.append([Transform3D(Basis(Vector3.UP, atan2(-fd.x, -fd.y) + (PI if e < 0.0 else 0.0)).scaled(Vector3.ONE * 1.6), Vector3(q.x, hf.height(q.x, q.y), q.y)), Color(0.03, 0.03, 0.04)])
	st._many("Fanion", fl, 600.0, self, false)
	var yaw := atan2(-d0.x, -d0.y); var ds := a + d0 * 4.0
	var l := Label3D.new(); l.text = "DÉPART"; l.font = font; l.font_size = 96; l.pixel_size = 0.0062; l.outline_size = 0; l.modulate = Color(0.05, 0.08, 0.14)
	l.position = Vector3(ds.x, hf.height(ds.x, ds.y) + 3.75, ds.y) + Vector3(sin(yaw), 0, cos(yaw)) * 0.5; l.rotation.y = yaw; l.double_sided = false; add_child(l)
	_beacon = MeshInstance3D.new(); _beacon.mesh = st.kit["Chevron"]; add_child(_beacon)
	var bm := StandardMaterial3D.new(); bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; bm.albedo_color = Color(1.0, 0.42, 0.05); _beacon.material_override = bm
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for g in gates: g["y"] = hf.height(g.c.x, g.c.y)
	_ghost = MeshInstance3D.new(); _ghost.mesh = st.kit["Skieur0"]
	var gm := ShaderMaterial.new(); gm.shader = load("res://shaders/ghost.gdshader"); _ghost.material_override = gm
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _ghost.visible = false; add_child(_ghost)
	visible = false
	var demo = JSON.parse_string(FileAccess.get_file_as_string("res://data/ghost.json")) if FileAccess.file_exists("res://data/ghost.json") else null
	if demo is Dictionary and demo.get("gates", 0) == gates.size(): guide = demo
	if FileAccess.file_exists(SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if j is Dictionary and j.get("gates", 0) == gates.size(): best = j

func begin() -> void:
	visible = true; state = "count"; count = 3.0; time = 0.0; next = 0; missed = 0; splits = []; _rec = []; split_t = 0.0
	_prev = Vector2(start_pos.x, start_pos.z); _ghost.visible = false; _count_i = 4; bad = false; sounds.clear()

func stop() -> void:
	state = "off"; visible = false

## rappel affiché pendant le compte à rebours
func goals() -> String:
	var t := ""
	for m in MEDALS: t += "%s %s     " % [str(m[0]).capitalize(), GameMenu.fmt(m[1])]
	var ref := best if best.has("time") else guide
	return t.strip_edges() + ("" if ref.is_empty() else "\nLe fantôme bleu fait %s%s" % [GameMenu.fmt(ref.time), " (ton record)" if best.has("time") else ""])

## prochaine médaille à viser
static func next_goal(t: float, miss: int) -> String:
	if miss > MAX_MISSED: return ""
	var out := ""
	for m in MEDALS:
		if t > m[1]: out = ("%s à %.2f s" % [str(m[0]).capitalize(), t - m[1]]).replace(".", ",")
	return out

func total() -> float: return time + missed * PENALTY

## appelé à chaque pas de physique
func step(dt: float, sk: Skier) -> void:
	if state != "run": return
	time += dt
	if _rec.size() * 0.1 <= time: _rec.append([snappedf(sk.pos.x, 0.01), snappedf(sk.pos.y, 0.01), snappedf(sk.pos.z, 0.01), snappedf(sk.yaw, 0.001), snappedf(sk.lean, 0.01)])
	var p := Vector2(sk.pos.x, sk.pos.z)
	if next < gates.size():
		var g: Dictionary = gates[next]
		if (p - g.c).dot(g.d) >= 0.0:
			var u := clampf((g.c - _prev).dot(g.d) / maxf(0.0001, (p - _prev).dot(g.d)), 0.0, 1.0)
			var x := absf((_prev.lerp(p, u) - g.c).dot(Vector2(-g.d.y, g.d.x)))
			if g.get("finish", false):
				if x <= FINISH + 4.0 and (p - g.c).dot(g.d) < 25.0: _finish(); return
				split_msg = "Passe sur la ligne d'arrivée"; split_t = 0.3; bad = true; _prev = p; return
			if x > WIDTH + 0.3:
				if not save: print("SLALOM porte %d manquée de %.1f m" % [next, x - WIDTH])
				missed += 1; split_msg = "Porte manquée  +%d s" % int(PENALTY); split_t = 1.6; bad = true; sounds.append("miss")
			else: sounds.append("gate")
			next += 1
			if next % 4 == 0:
				splits.append(total())
				var i := splits.size() - 1
				var ref := best if best.has("splits") else guide
				if ref.has("splits") and i < ref.splits.size():
					split_msg = "%+.2f s" % (total() - ref.splits[i]); split_t = 2.2; bad = total() > ref.splits[i]
	_prev = p

func _finish() -> void:
	state = "done"
	var t := total()
	var medal := ""
	for m in MEDALS:
		if t <= m[1] and missed <= MAX_MISSED: medal = m[0]; break
	if medal != "": sounds.append("medal")
	var record: bool = best.is_empty() or t < best.time
	var old: float = best.get("time", 0.0)
	last_run = {"time": t, "splits": splits, "ghost": _rec, "gates": gates.size()}
	if record and save:
		best = {"time": t, "splits": splits, "ghost": _rec, "gates": gates.size()}
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(best))
	finished.emit({"time": t, "missed": missed, "medal": medal, "record": record, "old": old, "best": best.get("time", t)})

func frame(dt: float) -> void:
	_t += dt
	_beacon.visible = next < gates.size() and state != "done"
	if _beacon.visible:
		var g: Dictionary = gates[next]
		_beacon.position = Vector3(g.c.x, g.y + (6.3 if g.get("finish", false) else 3.6) + sin(_t * 5.0) * 0.18, g.c.y); _beacon.rotation.y = atan2(g.d.x, g.d.y)
		_beacon.scale = Vector3.ONE * (1.3 + 0.08 * sin(_t * 5.0))
	if state == "count":
		if ceili(count) < _count_i: _count_i = ceili(count); sounds.append("beep")
		count -= dt
		if count <= 0.0: state = "run"; sounds.append("go")
	split_t = maxf(0.0, split_t - dt)
	var g: Array = (best if best.has("ghost") else guide).get("ghost", [])
	var i := int(time / 0.1)
	_ghost.visible = state == "run" and i < g.size() - 1
	if _ghost.visible:
		var a: Array = g[i]; var b: Array = g[i + 1]; var u := fmod(time, 0.1) / 0.1
		_ghost.position = Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), u)
		_ghost.set_instance_shader_parameter("fade", smoothstep(4.0, 8.0, _ghost.position.distance_to(Vector3(_prev.x, _ghost.position.y, _prev.y))))
		_ghost.basis = Basis(Vector3.UP, lerp_angle(a[3], b[3], u)) * Basis(Vector3.BACK, lerpf(a[4], b[4], u) * 0.6)
