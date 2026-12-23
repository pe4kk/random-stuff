## Plan des pistes plein écran (M) et mini-carte. Le fond est data/map.jpg (2 m/px, tout le terrain).
## Molette : zoom ; glisser : déplacer ; clic : téléportation, n'importe où (les ronds sont des départs tout prêts).
class_name MapView
extends Control

signal teleport(lift_index: int)
signal teleport_at(world: Vector2)      # clic n'importe où sur la carte
signal race(line: Dictionary)          # clic sur le losange d'une piste chronométrée
signal closed
var races: Array = []            # {at, col, line}
var chrono: Chrono

var tex: Texture2D
var half := 4096.0
var mid := Vector2.ZERO          # centre du terrain
var mini := false
var center := Vector2.ZERO       # monde (x, z) au centre de la vue
var mpp := 3.0                   # mètres par pixel écran
var player := Vector3.ZERO
var player_yaw := 0.0
var lifts: Array = []            # [{name, top: Vector2, bottom: Vector2}]
var _drag := false
var _drag_from := Vector2.ZERO
var _drag_center := Vector2.ZERO
var _moved := false
var font: Font
var info: Callable                # (monde) -> texte affiché sous la souris
var _hover := Vector2(-1, -1)
var _disc := PackedVector2Array()
const BAR := 74.0                # bandeau du haut
var sel := -1                    # sommet choisi au clavier ou à la manette

## sommet suivant dans une direction de l'écran
func move_sel(dir: Vector2) -> void:
	var from: Vector2 = lifts[sel].top if sel >= 0 else center
	var best := INF; var pick := sel
	for i in lifts.size():
		if i == sel: continue
		var d: Vector2 = lifts[i].top - from
		var along := d.dot(dir)
		if along < 5.0: continue
		var score := along + 2.2 * absf(d.cross(dir))
		if score < best: best = score; pick = i
	sel = pick
	if sel >= 0: center = center.lerp(lifts[sel].top, 0.6)
	queue_redraw()

func _init(t: Texture2D, lift_list: Array, is_mini := false) -> void:
	tex = t
	lifts = lift_list
	mini = is_mini
	mouse_filter = Control.MOUSE_FILTER_IGNORE if mini else Control.MOUSE_FILTER_STOP
	font = ThemeDB.fallback_font

func world_to_screen(w: Vector2) -> Vector2: return size / 2.0 + (w - center) / mpp
func screen_to_world(s: Vector2) -> Vector2: return center + (s - size / 2.0) * mpp

## couloirs en forêt : pointillés verts
const GLADE := Color(0.25, 0.85, 0.45)
func _glades(rad: float) -> void:
	for l in lifts:
		if not l.has("line"): continue
		if mini:
			if not l.has("line_box"): var b := Rect2(l.line[0], Vector2.ZERO); for q in l.line: b = b.expand(q); l.line_box = b
			if not (l.line_box as Rect2).grow(rad * mpp + 1.0).has_point(center): continue
		for q in l.line:
			var p := world_to_screen(q)
			if p.distance_to(size / 2.0) < rad: draw_circle(p, 2.6 if mini else 3.4, GLADE)

func _draw() -> void:
	if not mini:                      # la carte remplit toujours l'écran
		mpp = minf(mpp, 2.0 * half / maxf(size.x, 1.0))
		var lim := Vector2(half, half) - size * mpp / 2.0
		center = center.clamp(mid - lim - Vector2(0, BAR * mpp), mid + lim)      # le haut du terrain reste visible sous le bandeau
	var r := Rect2(Vector2.ZERO, size)
	if mini:
		draw_circle(size / 2.0, size.x / 2.0, Color(0.045, 0.085, 0.14, 0.9))
	else:
		draw_rect(r, Color(0.08, 0.1, 0.14, 0.92))
	# portion de la carte visible
	var tl := screen_to_world(Vector2.ZERO)
	var br := screen_to_world(size)
	var px := tex.get_width() / (2.0 * half)
	var src := Rect2((tl - mid + Vector2(half, half)) * px, (br - tl) * px)
	if mini:
		# carte circulaire : on dessine en bandes horizontales découpées au disque
		var rad := size.x / 2.0
		var n := 48
		if maxf(absf(center.x - mid.x), absf(center.y - mid.y)) + rad * mpp < half:      # loin des bords du relevé : un seul polygone au lieu de 96 rectangles
			n = 0
			if _disc.is_empty(): for i in 96: _disc.append(Vector2.from_angle(TAU * i / 96.0))
			var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var o := (center - mid + Vector2(half, half)) / (2.0 * half); var w := rad * mpp / (2.0 * half)
			for d in _disc: pts.append(size / 2.0 + d * rad); uvs.append(o + d * w)
			draw_colored_polygon(pts, Color(0.86, 0.89, 0.96), uvs, tex)
		for i in n:
			var y0 := size.y * i / n
			var y1 := size.y * (i + 1) / n
			var yc := (y0 + y1) / 2.0 - rad
			var hw := sqrt(maxf(0.0, rad * rad - yc * yc))
			var dst := Rect2(rad - hw, y0, 2.0 * hw, y1 - y0)
			var s0 := screen_to_world(dst.position)
			var s1 := screen_to_world(dst.end)
			draw_rect(dst.grow_individual(0, 0, 0, 0.5), Color(0.70, 0.76, 0.85))      # au-delà du terrain : fond uni
			var in0 := s0.clamp(mid - Vector2(half, half), mid + Vector2(half, half)); var in1 := s1.clamp(mid - Vector2(half, half), mid + Vector2(half, half))
			if in1.x <= in0.x or in1.y <= in0.y: continue
			var k := dst.size / (s1 - s0)
			draw_texture_rect_region(tex, Rect2(dst.position + (in0 - s0) * k, (in1 - in0) * k), Rect2((in0 - mid + Vector2(half, half)) * px, (in1 - in0) * px), Color(0.86, 0.89, 0.96))
		draw_arc(size / 2.0, rad - 2.0, 0, TAU, 72, Color(0.045, 0.085, 0.14, 0.92), 7.0, true)
		_glades(size.x / 2.0 - 8.0)
	else:
		draw_rect(r, Color(0.80, 0.86, 0.92))
		var w0 := world_to_screen(mid - Vector2(half, half)); var w1 := world_to_screen(mid + Vector2(half, half))
		draw_texture_rect(tex, Rect2(w0, w1 - w0), false)
		_glades(1e6)
		var busy: Array[Rect2] = [Rect2(0, 0, size.x, 84)]
		for i in lifts.size():
			var l: Dictionary = lifts[i]
			var p := world_to_screen(l.top)
			var on := i == sel; var wood: bool = l.has("line") and mpp > 3.4 and not on      # vue d'ensemble : la forêt s'efface derrière les sommets
			if wood: draw_circle(p, 6.0, Color(0.05, 0.09, 0.15)); draw_circle(p, 4.5, GLADE); continue
			draw_circle(p, 15.0 if on else 11.0, Color(1.0, 0.48, 0.12) if on else (GLADE if l.has("line") else Color(1, 1, 1)))
			draw_arc(p, 15.0 if on else 11.0, 0, TAU, 28, Color(0.05, 0.09, 0.15), 3.0)
			var fs := 30 if on else 25
			var tw := font.get_string_size(l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			for o in [Vector2(20, 9), Vector2(-20 - tw, 9), Vector2(-tw / 2.0, -20), Vector2(-tw / 2.0, 40)]:
				var box := Rect2(p + o - Vector2(4, fs), Vector2(tw + 8, fs + 8))
				if not on and busy.any(func(q): return q.intersects(box)): continue        # nom masqué plutôt que superposé
				busy.append(box)
				draw_string_outline(font, p + o, l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 9, Color(1, 1, 1, 0.95))
				draw_string(font, p + o, l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.05, 0.09, 0.15))
				break
		for rc in races:                   # losange à la couleur de la piste, cerclé de la médaille obtenue
			var p := world_to_screen(rc.at); var b := float(chrono.best.get(rc.line.name, {}).get("time", 0.0)); var md := chrono.medal(rc.line.name, b) if b > 0.0 else ""
			for e in [[13.0, Color(0.05, 0.09, 0.15)], [11.0, Chrono.MCOL.get(md, Color.WHITE)], [6.5, rc.col]]:
				var k: float = e[0]; draw_colored_polygon(PackedVector2Array([p + Vector2(0, -k), p + Vector2(k, 0), p + Vector2(0, k), p + Vector2(-k, 0)]), e[1])
		draw_rect(Rect2(0, 0, size.x, 74), Color(0.045, 0.085, 0.14))
		draw_string(font, Vector2(36, 49), "Clique où tu veux : tu pars de là    (ronds blancs : sommets, verts : forêt, losanges : pistes chronométrées)    molette : zoom    M : fermer", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1))
		var rh := _race(_hover) if _hover.y > BAR and not _drag else {}; var dh := _dot(_hover)
		if not rh.is_empty() or (dh >= 0 and lifts[dh].has("line") and _hover.y > BAR):
			var ln: Dictionary = rh.line if not rh.is_empty() else {}
			if ln.is_empty():
				for l in chrono.lines: if l.name == lifts[dh].name: ln = l
			if not ln.is_empty(): _tag(_hover, chrono.card(ln))
		elif _hover.y > BAR and not _drag and dh < 0:      # viseur
			draw_arc(_hover, 13.0, 0, TAU, 28, Color(0.05, 0.09, 0.15), 6.0, true); draw_arc(_hover, 13.0, 0, TAU, 28, Color(1.0, 0.48, 0.12), 3.0, true); draw_circle(_hover, 3.0, Color(1.0, 0.48, 0.12))
			var t: String = info.call(screen_to_world(_hover)) if info.is_valid() else ""
			_tag(_hover, t)
	# joueur : flèche orientée
	var pp := world_to_screen(Vector2(player.x, player.z))
	var f := Vector2(sin(player_yaw), cos(player_yaw))
	var sd := Vector2(-f.y, f.x)
	var k := 9.0 if mini else 12.0
	draw_colored_polygon(PackedVector2Array([pp + f * k * 1.4, pp - f * k * 0.8 + sd * k * 0.8, pp - f * k * 0.4, pp - f * k * 0.8 - sd * k * 0.8]), Color(0.95, 0.15, 0.1))

func _tag(at: Vector2, t: String) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var o := at + Vector2(24 if at.x + w + 50.0 < size.x else -36.0 - w, 9)
	draw_rect(Rect2(o - Vector2(8, 26), Vector2(w + 16, 36)), Color(0.045, 0.085, 0.14, 0.92)); draw_string(font, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1))

func _race(p: Vector2) -> Dictionary:
	var out := {}; var bd := 16.0; var i := _dot(p)
	if i >= 0: bd = minf(bd, world_to_screen(lifts[i].top).distance_to(p))
	for r in races:
		var d := world_to_screen(r.at).distance_to(p)
		if d < bd: bd = d; out = r
	return out

## rond sous ce point de l'écran, ou -1
func _dot(p: Vector2) -> int:
	for i in lifts.size():
		if world_to_screen(lifts[i].top).distance_to(p) < 18.0: return i
	return -1

func _gui_input(e: InputEvent) -> void:
	if mini: return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				var before := screen_to_world(mb.position)
				mpp = clampf(mpp * (0.87 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15), 0.4, 6.0)
				center += before - screen_to_world(mb.position)
				queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = true; _moved = false; _drag_from = mb.position; _drag_center = center
			else:
				_drag = false
				if not _moved:
					var i := _dot(mb.position)
					var rc := _race(mb.position)
					if not rc.is_empty() and mb.position.y > BAR: race.emit(rc.line)
					elif i >= 0: teleport.emit(i)
					elif mb.position.y > BAR: teleport_at.emit(screen_to_world(mb.position))
	elif e is InputEventMouseMotion and not _drag:
		_hover = (e as InputEventMouseMotion).position; queue_redraw()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if mm.position.distance_to(_drag_from) > 4.0: _moved = true
		center = _drag_center - (mm.position - _drag_from) * mpp
		queue_redraw()
