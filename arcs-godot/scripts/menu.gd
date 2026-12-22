## Menus (accueil, pause, réglages, résultat du slalom) et thème commun de l'interface. Clavier, souris et manette.
class_name GameMenu
extends Control

signal action(id: String)
const ACCENT := Color(1.0, 0.48, 0.12)
const INK := Color(0.045, 0.085, 0.14)
var opts := {"quality": 2, "fps": false, "volume": 0.8, "sens": 1.0, "shake": true, "mood": 1, "trees": 0, "trees_v": 0}
var page := ""
var bold: Font
var _box: VBoxContainer
var _shade: TextureRect
var _from := "home"
var _opened := 0
const OPTS := "user://options.json"

func _init(font: Font, font_bold: Font) -> void:
	bold = font_bold
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var th := Theme.new(); th.default_font = font; th.default_font_size = 28
	for st in [["normal", Color(1, 1, 1, 0.10)], ["hover", Color(1, 1, 1, 0.22)], ["focus", Color(0, 0, 0, 0)], ["pressed", ACCENT]]:
		var sb := StyleBoxFlat.new(); sb.bg_color = st[1]; sb.set_corner_radius_all(6); sb.content_margin_left = 24; sb.content_margin_right = 24; sb.content_margin_top = 11; sb.content_margin_bottom = 11
		if st[0] == "focus": sb.set_border_width_all(3); sb.border_color = ACCENT; sb.draw_center = false
		th.set_stylebox(st[0], "Button", sb)
	th.set_color("font_color", "Button", Color.WHITE); th.set_color("font_hover_color", "Button", Color.WHITE); th.set_color("font_focus_color", "Button", Color.WHITE)
	theme = th
	_shade = TextureRect.new(); _shade.set_anchors_preset(Control.PRESET_FULL_RECT); _shade.anchor_right = 0.55; _shade.stretch_mode = TextureRect.STRETCH_SCALE; _shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.45, 1.0]); g.colors = PackedColorArray([Color(INK, 0.90), Color(INK, 0.74), Color(INK, 0.0)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.width = 256; gt.height = 4; _shade.texture = gt; add_child(_shade)
	_box = VBoxContainer.new(); _box.set_anchors_preset(Control.PRESET_LEFT_WIDE); _box.offset_left = 90; _box.offset_right = 610; _box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 14); add_child(_box)
	if FileAccess.file_exists(OPTS):
		var j = JSON.parse_string(FileAccess.get_file_as_string(OPTS))
		if j is Dictionary: opts.merge(j, true)
	if int(opts.trees_v) < 1: opts.trees_v = 1; opts.trees = 0      # les arbres variés remplacent une fois l'ancien choix
	visible = false

func label(t: String, size: int, col := Color.WHITE, f: Font = null) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if f: l.add_theme_font_override("font", f)
	_box.add_child(l); return l

func button(t: String, id: String) -> Button:
	var b := Button.new(); b.text = t; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(520, 0)
	b.pressed.connect(func():
		if page in ["run", "result"] and Time.get_ticks_msec() - _opened < 700: return      # Espace sert aussi à sauter
		action.emit(id)); _box.add_child(b); return b

func close() -> void:
	visible = false; page = ""

func open(p: String, data := {}) -> void:
	page = p; visible = true; _opened = Time.get_ticks_msec()
	for c in _box.get_children(): _box.remove_child(c); c.queue_free()
	var first: Button
	match p:
		"home":
			_from = p
			_crest(); var tl := label("LES ARCS", 176, Color.WHITE, bold); tl.autowrap_mode = TextServer.AUTOWRAP_OFF; tl.add_theme_constant_override("line_spacing", -40); label("Arc 1600 · " + ["plein soleil", "fin d'après-midi", "dernière descente"][int(opts.mood)], 34, Color(1, 1, 1, 0.8))
			_gap(26)
			first = button("Descente libre", "free"); button("Slalom chronométré · Cachette", "slalom"); button("Choisir mon départ sur le plan", "map"); button("Réglages", "options"); button("Quitter", "quit")
			if data.get("best", 0.0) > 0.0: _gap(10); label("Record du slalom : " + fmt(data.best), 26, ACCENT)
		"pause":
			_from = p
			label("Pause", 76, Color.WHITE, bold); _gap(16)
			first = button("Reprendre", "resume")
			button("Refaire le slalom" if data.get("slalom", false) else "Recommencer · " + str(data.get("start", "")), "restart")
			button("Descente libre" if data.get("slalom", false) else "Slalom chronométré · Cachette", "free" if data.get("slalom", false) else "slalom")
			button("Changer de départ (plan)", "map"); button("Réglages", "options"); button("Écran d'accueil", "home")
			_gap(12); label("←→ tourner   ↑ schuss   ↓ freiner   Espace saut\nC caméra   clic droit : regarder   molette : zoom\nEn l'air :  ←→ rotation   ↓ backflip   ↑ frontflip   Espace grab\nR recommencer d'en haut   T revenir sur la piste\nM plan   N son   F11 fenêtre", 23, Color(1, 1, 1, 0.72))
		"options":
			label("Réglages", 76, Color.WHITE, bold); _gap(16)
			first = _cycle("Lumière", Mood.NAMES, "mood"); _cycle("Sapins", ["Variés (détaillés)", "Épicéas", "Enneigés", "Cônes nets", "Élancés", "Étoilés (anciens)"], "trees"); _cycle("Qualité", ["Légère", "Moyenne", "Haute"], "quality"); _cycle("Images par seconde", ["Masquées", "Affichées"], "fps"); _cycle("Volume", ["0 %", "20 %", "40 %", "60 %", "80 %", "100 %"], "volume"); _cycle("Sensibilité des virages", ["Douce", "Normale", "Vive"], "sens")
			_cycle("Secousses de caméra", ["Non", "Oui"], "shake")
			_gap(12); button("Retour", "back")
		"run":
			_from = "pause"
			label("En bas !", 60, Color(1, 1, 1, 0.8), bold); label(fmt(data.time), 128, Color.WHITE, bold)
			label("Vitesse maximale   %d km/h\nDistance   %.1f km      Dénivelé   %d m\nSauts   %d      Plus long   %d m" % [data.vmax, data.dist / 1000.0, data.drop, data.jumps, data.best_jump], 32, Color(1, 1, 1, 0.92))
			if int(data.get("style", 0)) > 0: label("Figures   %d points      Meilleure   %s  (%d)" % [data.style, data.best_trick, data.best_pts], 32, ACCENT)
			if data.get("records", []).size() > 0: label("\n".join(PackedStringArray(data.records)), 30, ACCENT)
			elif data.get("best", 0.0) > 0.0: label("Record sur cette descente : " + fmt(data.best), 28, Color(1, 1, 1, 0.75))
			if data.falls > 0: label("Chutes   %d" % data.falls, 28, Color(1, 1, 1, 0.7))
			else: label("Aucune chute", 28, ACCENT)
			_gap(18); first = button("Refaire · " + str(data.get("start", "")), "restart"); button("Partir d'ailleurs (plan)", "map"); button("Slalom chronométré · Cachette", "slalom"); button("Continuer d'ici", "resume")
		"result":
			label("Arrivée", 60, Color(1, 1, 1, 0.8), bold); label(fmt(data.time), 128, Color.WHITE, bold)
			var medal: String = data.medal
			if medal != "": label("MÉDAILLE D'" + medal if medal != "BRONZE" else "MÉDAILLE DE BRONZE", 40, {"OR": Color(1, 0.8, 0.25), "ARGENT": Color(0.82, 0.87, 0.93), "BRONZE": Color(0.88, 0.56, 0.32)}[medal], bold)
			if data.record: label("Nouveau record !" + ("" if data.old <= 0.0 else "  (%.2f s de mieux)" % (data.old - data.time)), 32, ACCENT)
			else: label("Record : %s  (+%.2f s)" % [fmt(data.best), data.time - data.best], 30, Color(1, 1, 1, 0.8))
			label("Portes manquées : %d" % data.missed if data.missed > 0 else "Aucune porte manquée", 28, Color(1, 1, 1, 0.8))
			var goal := Slalom.next_goal(data.time, data.missed)
			if goal != "": label(goal, 30, Color(1, 1, 1, 0.9))
			if data.missed > Slalom.MAX_MISSED: label("Pas de médaille au-delà de %d portes manquées" % Slalom.MAX_MISSED, 26, Color(1, 1, 1, 0.65))
			_gap(18); first = button("Recommencer", "restart"); button("Continuer à skier", "leave"); button("Descente libre", "free"); button("Écran d'accueil", "home")
	if first: first.grab_focus.call_deferred()

## la crête des Arcs, au trait, au-dessus du titre
func _crest() -> void:
	var c := Control.new(); c.custom_minimum_size = Vector2(520, 84); _box.add_child(c)
	c.draw.connect(func():
		c.draw_polyline(PackedVector2Array([Vector2(4, 80), Vector2(70, 40), Vector2(104, 56), Vector2(176, 6), Vector2(214, 42), Vector2(244, 28), Vector2(330, 80)]), Color.WHITE, 7.0, true)
		c.draw_polyline(PackedVector2Array([Vector2(150, 80), Vector2(196, 58), Vector2(172, 44), Vector2(186, 24)]), ACCENT, 7.0, true))

func _gap(h: int) -> void:
	var c := Control.new(); c.custom_minimum_size.y = h; _box.add_child(c)

func _cycle(t: String, names: Array, key: String) -> Button:
	var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(520, 0); _box.add_child(b)
	var idx := func() -> int:
		match key:
			"fps": return int(opts.fps)
			"shake": return int(opts.shake)
			"mood": return int(opts.mood)
			"trees": return clampi(int(opts.trees), 0, 5)
			"volume": return roundi(opts.volume * 5.0)
			"sens": return [0.75, 1.0, 1.3].find(snappedf(opts.sens, 0.01)) if [0.75, 1.0, 1.3].has(snappedf(opts.sens, 0.01)) else 1
		return int(opts.quality)
	var show := func(): b.text = "%s :  %s" % [t, names[idx.call()]]
	show.call()
	b.pressed.connect(func():
		var i: int = (idx.call() + 1) % names.size()
		match key:
			"fps": opts.fps = i == 1
			"shake": opts.shake = i == 1
			"mood": opts.mood = i
			"trees": opts.trees = i
			"volume": opts.volume = i / 5.0
			"sens": opts.sens = [0.75, 1.0, 1.3][i]
			_: opts.quality = i
		show.call()
		var f := FileAccess.open(OPTS, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(opts))
		action.emit("apply"))
	return b

static func fmt(t: float) -> String:
	var c := roundi(t * 100.0)
	return "%d:%02d.%02d" % [c / 6000, (c / 100) % 60, c % 100]
