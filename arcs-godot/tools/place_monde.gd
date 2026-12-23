extends SceneTree
## Place les choses à découvrir sur tout le terrain -> data/monde.json. Usage : godot --headless --path . -s tools/place_monde.gd
## Chaque lieu part de sa vraie position (OpenStreetMap) puis glisse vers la place libre la plus proche ; les cases de 512 m restées vides reçoivent une trouvaille selon l'altitude et la forêt.
const REAL := [      # nom, sorte, x, z, scène, réglage de la place
	["Aiguille Rouge", "sommet", 3850, 4085, "croix", "haut"], ["Signal de l'Aiguille Rouge", "sommet", 4058, 3345, "cairn", "haut"], ["Pointe des Arandelières", "sommet", 3615, 4543, "croix", "haut"],
	["Aiguille Grive", "sommet", 401, 4504, "croix", "haut"], ["Roc du Grand Renard", "sommet", 413, 4123, "cairn", "haut"], ["Aiguille Rousse", "sommet", -143, 5266, "croix", "haut"],
	["Mont de la Gurraz", "sommet", 5697, 5236, "croix", "haut"], ["Grand Rocher", "sommet", 5600, 5338, "cairn", "haut"], ["Aiguille du Saint-Esprit", "sommet", 3739, 5801, "croix", "haut"],
	["Le Grand Col", "col", 3827, 4964, "panorama", "plat"], ["Col de la Chal", "col", 1688, 4592, "panorama", "plat"], ["Col du Grand Renard", "col", 360, 3628, "renard_col", "plat"], ["Col des Frettes", "col", 658, 2339, "panorama", "plat"], ["Col d'Entreporte", "col", -19, 5083, "cairn", "plat"], ["Col de la Gurraz", "col", 5391, 5767, "cairn", "plat"],
	["Ancien glacier de Turio", "col", 3414, 5445, "glacier", "plat"],
	["Arc 1600", "village", -571, -408, "", "libre"], ["Arc 1800", "village", -1694, 1990, "", "libre"], ["Arc 1950", "village", 2115, 1850, "horloge", "plat"], ["Arc 2000", "village", 2481, 1930, "", "libre"], ["Villaroger", "village", 5660, -410, "panneau", "plat"], ["Le Planay", "village", 5697, 546, "panneau", "plat"],
	["Courbaton", "village", -433, -1439, "panneau", "plat"], ["Les Chavonnes", "village", 2319, -178, "panneau", "plat"], ["Les Têtes", "village", 1712, -767, "panneau", "plat"], ["La Chenal", "village", -1709, -901, "panneau", "plat"], ["Pierre Grosse", "village", 2518, -1015, "panneau", "plat"], ["Planchamp", "village", 3520, -1496, "panneau", "plat"], ["Les Granges", "village", -1388, -1588, "panneau", "plat"], ["La Maïtaz", "village", -1880, 2880, "panneau", "plat"], ["Pré Derrière", "village", 4779, -754, "chapelle", "plat"], ["Le Châtelet", "village", 5018, -955, "panneau", "plat"], ["Le Replat", "village", 4488, -350, "panneau", "plat"], ["Le Mia", "village", 4966, -20, "panneau", "plat"], ["Le Chail", "village", 115, 5543, "panneau", "plat"],
	["Viclaire", "village", 4480, -1700, "chapelle", "plat"], ["La Crête du Dragon", "sommet", 2080, 5585, "dragon", "haut"], ["Le hameau perdu", "lieu", 1059, 5713, "hameau", "plat"], ["La scierie abandonnée", "lieu", 3900, -900, "scierie", "plat"],
	["Altiport", "restaurant", -95, 1465, "", "libre"], ["L'Arpette", "restaurant", -236, 1360, "", "libre"], ["Blanche Murée", "restaurant", -779, 3222, "", "libre"], ["Chalet le Solliet", "restaurant", 3943, -18, "", "libre"], ["Snack du Bois de l'Ours", "restaurant", 2507, 1988, "", "libre"], ["Le Faitout", "restaurant", -1748, 2450, "", "libre"], ["La Fruitière", "restaurant", -1182, 2120, "", "libre"], ["Beautiful Organic Break", "restaurant", 2865, 3793, "", "libre"], ["Goyet", "restaurant", 5050, -562, "", "libre"],
]
const SECTORS := {"Arc 1600": Vector2(-200, 100), "Arc 1800": Vector2(-700, 2300), "Vallandry – Peisey": Vector2(-900, 4300), "Arc 2000": Vector2(2100, 2400), "Aiguille Rouge": Vector2(3650, 4000), "Villaroger": Vector2(4000, -300)}
const DROP := ["4101,3361", "2052,5613", "2582,1173", "3559,4540", "383,4145", "5355,-760", "772,-1170", "-1854,4748"]      # étoiles que le robot de tests/monde.gd n'attrape pas
var ways: Array[Vector2] = []
var m; var c: HeightField; var rng := RandomNumberGenerator.new(); var used: Array[Vector2] = []; var out := []; var names := {}
func slope(x: float, z: float, r := 5.0) -> float: return rad_to_deg(acos(clampf(c.normal(x, z, r).y, 0.0, 1.0)))
func room(p: Vector2, r: float, piste := 14.0) -> bool:
	if not c.inside(p.x, p.y, 110.0) or m.forest.nearest(p.x, p.y, r + 1.0).d < r or m.rocks.nearest(p.x, p.y, r + 1.0).i >= 0 and m.rocks.nearest(p.x, p.y, r + 1.0).d < r: return false
	if not m.station.hit(p, r + 2.0).is_empty() or not m.station.pylon(p, r + 2.0).is_empty() or m.solids.cliff(p.x, p.y) > c.height(p.x, p.y) + 0.1: return false
	for a in 12:
		var d := Vector2.from_angle(a * TAU / 12.0)
		if piste > 0.0 and m.mask.piste(p.x + d.x * piste, p.y + d.y * piste) > 0.05: return false
	for q in ways: if q.distance_to(p) < r + 9.0: return false      # le couloir des itinéraires et des sauts reste libre
	return not used.any(func(q): return q.distance_to(p) < 45.0)
func spot(at: Vector2, reach: float, r: float, lim: float, piste := 14.0, high := false) -> Vector2:
	var best := Vector2.INF; var bs := 1e9
	for i in 900:
		var p := at + Vector2.from_angle(i * 2.39996) * reach * sqrt(i / 900.0)
		if not c.inside(p.x, p.y, 110.0): continue
		var sl := slope(p.x, p.y, maxf(3.0, r * 0.8)); var sc := p.distance_to(at) * (0.15 if high else 1.0) + sl * 1.2 - (c.height(p.x, p.y) * 1.0 if high else 0.0)
		if sc < bs and sl < lim and room(p, r, piste): bs = sc; best = p
	return best
func sector(p: Vector2) -> String:
	var b := ""; var bd := 1e9
	for k in SECTORS: if (SECTORS[k] as Vector2).distance_to(p) < bd: bd = SECTORS[k].distance_to(p); b = k
	return b
func down(p: Vector2) -> float: var n := c.normal(p.x, p.y, 8.0); return atan2(n.x, n.z)
## pièces d'une scène : [modèle, x, z, cap, échelle] autour du lieu ; le relief sous chaque pièce donne sa hauteur
func scene(k: String, y: float) -> Array:
	var R := func(a: float, b: float): return rng.randf_range(a, b)
	match k:
		"croix": return [["Croix", 0, 0, y, 2.1], ["Cairn", 3.4, -1.0, 1, 0.8]]      # visible à plus d'un kilomètre
		"horloge": return [["Horloge", 0, 0, y, 1.0]]
		"chapelle": return [["Chapelle", 0, 0, y, 1.0]]
		"dragon": return [["Cairn", 0, 0, 1, 2.2], ["Croix", 5, 2, y, 1.2]]
		"hameau": return [["Refuge", 0, 0, y, 1.0], ["Alpage", 13, -6, y + 0.5, 1.0], ["Feu", 4, 8, y, 1.0], ["Ratelier", -6.5, 5, y, 1.0]]
		"scierie": return [["Alpage", 0, 0, y, 1.2], ["Dameuse", 11, 3, y + 0.7, 0.9], ["Feu", -4, 7, y, 1.0]]
		"cairn": return [["Cairn", 0, 0, R.call(0, 6), 2.3], ["Cairn", 3.6, -1.9, R.call(0, 6), 1.0]]
		"panorama": return [["Panorama", 0, 0, y, 1.0]]
		"renard_col": return [["Cairn", 0, 0, 0, 1.2], ["Renard", 2.4, 1.8, y, 1.1]]
		"glacier": return [["ArcheGlace", 0, 0, y, 1.35], ["Cristaux", 13, -5, 0, 1.2], ["Cristaux", -14, 4, 2, 1.0], ["Cristaux", 11, 9, 4, 0.7]]
		"panneau": return [["Panneau", 0, 0, y, 1.0]]
		"bouquetins", "chamois":
			var o := []; for i in (5 if k == "bouquetins" else 4): var a: float = i * 1.5 + R.call(-0.3, 0.3); o.append([("Bouquetin_%d" % (i % 3)) if k == "bouquetins" else ("Chamois_%d" % (i % 2)), cos(a) * (1.5 + i * 0.9), sin(a) * (1.5 + i * 0.9), R.call(0, 6.28), R.call(0.85, 1.05) if i < 4 else 0.62])
			return o
		"refuge": return [["Refuge", 0, 0, y, 1.0], ["Cairn", 7, 5, 1, 0.8], ["Ratelier", -6.5, 5.0, y, 1.0]]
		"alpage": return [["Alpage", 0, 0, y, 1.0]]
		"igloos": return [["Igloo", 0, 0, y, 1.0], ["Igloo", 6.0, 2.5, y - 0.7, 0.8], ["Feu", 1.5, 6.0, y, 1.0], ["Igloo", -5.5, 4.0, y + 0.9, 0.75]]
		"glace": return [["ArcheGlace", 0, 0, y, 1.1], ["Cristaux", 11, 3, 1, 0.9]]
		"cristaux": return [["Cristaux", 0, 0, 0, 1.4], ["Cristaux", 5, 2, 2, 0.8], ["Cristaux", -4, -3, 4, 0.9], ["Cristaux", 2, 6, 5, 0.6]]
		"arche": return [["ArcheRoche", 0, 0, y, 1.1]]
		"dameuse": return [["Dameuse", 0, 0, y + 0.4, 1.0]]
		"pylone": return [["VieuxPylone", 0, 0, y + 1.57, 1.0]]
		"camp": return [["Tipi", 0, 0, y, 1.0], ["Tipi", 7.5, 1.5, y - 0.6, 0.85], ["Feu", 3.0, 6.0, y, 1.0]]
		"feu": return [["Feu", 0, 0, y, 1.0], ["Lievre", 6, 3, 1, 1.2]]
		"renard": return [["Renard", 0, 0, y, 1.15], ["Renard", 1.7, 1.2, y + 1.2, 0.75]]
		"lievres": return [["Lievre", 0, 0, 0, 1.3], ["Lievre", 1.6, 1.0, 2, 1.1], ["Lievre", -1.1, 1.9, 4, 1.2], ["Lievre", 2.9, -0.6, 5, 1.0]]
		"yeti": return [["Yeti", 0, 0, y, 1.1], ["Igloo", 7, -3, y, 1.0], ["Feu", 1.0, 6.5, y, 1.0]]
	return []
const TITLE := {"bouquetins": "Les bouquetins", "chamois": "Les chamois", "refuge": "Le refuge", "alpage": "Le chalet d'alpage", "igloos": "Les igloos", "glace": "L'arche de glace", "cristaux": "Les aiguilles de glace", "arche": "L'arche de pierre", "dameuse": "La dameuse oubliée", "pylone": "Le vieux télésiège", "camp": "Le camp des trappeurs", "feu": "Le feu de camp", "renard": "Les renards", "lievres": "Les lièvres blancs", "yeti": "Le yéti"}
const ROOM := {"glacier": 9.0, "glace": 8.0, "arche": 9.0, "refuge": 7.0, "igloos": 7.0, "camp": 7.0, "yeti": 8.0, "alpage": 5.0, "horloge": 3.0, "chapelle": 5.0, "hameau": 9.0, "scierie": 8.0, "croix": 1.6, "dragon": 1.6}
func put(nm: String, kind: String, p: Vector2, sc: String) -> void:
	used.append(p); var y := down(p); var it := {"n": nm, "k": kind, "s": sector(p), "x": snappedf(p.x, 0.1), "z": snappedf(p.y, 0.1), "m": []}
	for q in scene(sc, 0.0):
		var o := Vector2(q[1], q[2]).rotated(-y); it.m.append([q[0], snappedf(p.x + o.x, 0.01), snappedf(p.y + o.y, 0.01), snappedf(q[3] + y, 0.01), q[4]])
	out.append(it); names[nm] = true
func of(nm: String) -> String:      # « de l'Aiguille Grive », « des Têtes », « du Col… »
	for e in [["L'", "de l'"], ["Les ", "des "], ["Le ", "du "], ["La ", "de la "]]: if nm.begins_with(e[0]): return e[1] + nm.substr(e[0].length())
	if nm.begins_with("Col") or nm.begins_with("Roc") or nm.begins_with("Mont") or nm.begins_with("Signal") or nm.begins_with("Grand"): return "du " + nm
	if nm.begins_with("Aiguille") or nm.begins_with("Ancien"): return "de l'" + nm
	if nm.begins_with("Pointe"): return "de la " + nm
	if nm.begins_with("Snack"): return "du " + nm
	if nm == "Altiport": return "de l'Altiport"
	return ("d'" if nm[0] in "AEIOUYÉ" else "de ") + nm
func _initialize() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame; m.set_process(false); m.menu.close(); c = m.core; rng.seed = 21; var lost := []
	if m.get("monde") != null: m.monde.free()
	var trails: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/itineraires.json"))
	for g in trails: for i in g.pts.size() - 1: ways.append(Vector2(g.pts[i][0], g.pts[i][1])); ways.append(Vector2((g.pts[i][0] + g.pts[i + 1][0]) / 2.0, (g.pts[i][1] + g.pts[i + 1][1]) / 2.0))
	for k in JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json")): for u in [-12.0, -4.0, 4.0, 12.0, 20.0, 28.0]: ways.append(Vector2(k.x + sin(k.yaw) * u, k.z + cos(k.yaw) * u))
	for r in REAL:
		var at := Vector2(r[2], r[3]); var wide: float = ROOM.get(r[4], 2.6); var p := at
		if r[5] == "haut": p = spot(at, 70.0, 1.6, 48.0, 5.0, true)
		elif r[5] == "plat": p = spot(at, 130.0, wide, 30.0, 9.0)
		if p == Vector2.INF: p = spot(at, 220.0, 1.6, 40.0, 5.0)
		if p == Vector2.INF: lost.append(r[0]); continue
		put(r[0], r[1], p, r[4])
	var lands: Array = out.duplicate(); var count := {}; var y0 := []
	# le yéti : une clairière perdue en haut de la forêt de Villaroger
	var yt := spot(Vector2(4650, 700), 420.0, 8.0, 20.0, 60.0); if yt != Vector2.INF: put("Le yéti", "secret", yt, "yeti")
	var cells := []; var skipped := 0
	for i in 16: for j in 16: cells.append(Vector2(-2048 + 512 * i + 256, -2048 + 512 * j + 256))
	for i in range(cells.size() - 1, 0, -1): var j := rng.randi() % (i + 1); var t0: Vector2 = cells[i]; cells[i] = cells[j]; cells[j] = t0
	for q in cells:
		if used.any(func(u): return absf(u.x - q.x) < 256.0 and absf(u.y - q.y) < 256.0): continue
		var p := spot(q, 330.0, 11.0, 21.0, 18.0); var small := p == Vector2.INF
		if small: p = spot(q, 340.0, 3.2, 30.0, 14.0)
		if p == Vector2.INF: skipped += 1; continue
		var h := c.height(p.x, p.y); var wood := 0; var near := false
		for a in 12:
			var d := Vector2.from_angle(a * TAU / 12.0); if m.forest.nearest(p.x + d.x * 22.0, p.y + d.y * 22.0, 9.0).i >= 0: wood += 1
			near = near or m.mask.piste(p.x + d.x * 45.0, p.y + d.y * 45.0) > 0.3
		var ch: Array = ["renard", "lievres", "feu"] if small and wood > 3 else ["chamois", "lievres"] if small and h < 2400.0 else ["bouquetins", "cristaux"] if small else ["camp", "alpage", "renard", "feu", "lievres", "igloos"] if wood > 3 else ["alpage", "igloos", "chamois", "arche", "pylone", "refuge"] if h < 2350.0 else ["refuge", "bouquetins", "glace", "arche", "igloos", "cristaux", "pylone"]
		if near and h < 2600.0 and not small: ch.append("dameuse")
		ch.sort_custom(func(a, b): return count.get(a, 0) * 10 + hash(a + str(q)) % 10 < count.get(b, 0) * 10 + hash(b + str(q)) % 10)
		var best := ""; var bd := 1e9
		for l in lands: var dd := Vector2(l.x, l.z).distance_to(p); if dd < bd: bd = dd; best = l.n
		for k in ch:
			var nm: String = TITLE[k] + " " + of(best)
			if names.has(nm): continue
			count[k] = count.get(k, 0) + 1; put(nm, "trouvaille" if count[k] <= 5 else "decor", p, k); break      # cinq de chaque sorte dans le carnet ; les autres se croisent, sans message
	# étoiles : au-dessus des sauts naturels, dans les couloirs, et près de chaque trouvaille
	var stars := []; var add := func(p: Vector3, gap: float):
		if c.inside(p.x, p.z, 90.0) and not stars.any(func(s): return Vector2(s[0] - p.x, s[2] - p.z).length() < gap): stars.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), sector(Vector2(p.x, p.z))])
	for g in JSON.parse_string(FileAccess.get_file_as_string("res://data/couloirs.json")):
		for u in [0.35, 0.72]: var q: Array = g.pts[int(u * (g.pts.size() - 1))]; add.call(Vector3(q[0], c.height(q[0], q[1]) + 1.3, q[1]), 60.0)
	for g in trails:                                               # itinéraires : trois étoiles qui se suivent, de loin en loin
		var u := 40
		while u < g.pts.size() - 12:
			for j in 3: var q: Array = g.pts[u + j * 3]; add.call(Vector3(q[0], c.height(q[0], q[1]) + 1.3, q[1]), 25.0)
			u += 55
	for k in JSON.parse_string(FileAccess.get_file_as_string("res://data/sauts.json")):
		if k.lieu == "vagues": continue
		var f := Vector2(sin(k.yaw), cos(k.yaw)); var p := Vector2(k.x, k.z) + f * 7.0
		if m.forest.nearest(p.x, p.y, 3.0).i < 0 and m.rocks.nearest(p.x, p.y, 3.0).i < 0: add.call(Vector3(p.x, maxf(c.height(k.x, k.z) + 1.1, c.height(p.x, p.y) + 1.5), p.y), 210.0)
	for it in out:
		if it.k in ["village", "restaurant"]: continue
		var p := Vector2(it.x, it.z); var y := down(p); var q := p + Vector2(sin(y), cos(y)) * 26.0
		var s := spot(q, 30.0, 2.5, 45.0, 0.0); if s != Vector2.INF: add.call(Vector3(s.x, c.height(s.x, s.y) + 1.3, s.y), 90.0)
	stars = stars.filter(func(s): return not DROP.has("%d,%d" % [roundi(s[0]), roundi(s[2])]))
	var f := FileAccess.open("res://data/monde.json", FileAccess.WRITE); f.store_string(JSON.stringify({"lieux": out, "etoiles": stars})); f.close()
	var by := {}; for it in out: if it.k != "decor": by[it.s] = by.get(it.s, 0) + 1
	var bs := {}; for s in stars: bs[s[3]] = bs.get(s[3], 0) + 1
	print("MONDE %d lieux %s ; %d étoiles %s ; cases sans place %d ; perdus %s ; sortes %s" % [out.size(), by, stars.size(), bs, skipped, lost, count]); quit()
