## Champ de hauteur régulier (X = est, Z = sud), lu depuis un fichier float32 brut, ou depuis quatre quarts (chemin avec %d : nord-ouest, nord-est, sud-ouest, sud-est).
class_name HeightField
extends RefCounted

var data: PackedFloat32Array
var n: int
var half: float
var cell: float
var texture: ImageTexture

var cx: float                    # centre du carré
var cz: float

func _init(path: String, size: int, half_size: float, center := Vector2.ZERO) -> void:
	n = size; cx = center.x; cz = center.y
	half = half_size
	cell = 2.0 * half / n
	var bytes := PackedByteArray()
	if path.contains("%d"):
		var row := n * 2
		for b in 2:
			var l := FileAccess.get_file_as_bytes(path % (b * 2)); var r := FileAccess.get_file_as_bytes(path % (b * 2 + 1))
			for j in n / 2: bytes.append_array(l.slice(j * row, (j + 1) * row)); bytes.append_array(r.slice(j * row, (j + 1) * row))
	else: bytes = FileAccess.get_file_as_bytes(path)
	data = bytes.to_float32_array()
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, bytes)
	texture = ImageTexture.create_from_image(img)

# champs de bosses : relief ajouté à 1 m de résolution, valeurs aux mètres entiers comme les sommets du terrain affiché, seulement là où il y en a :
# des pages de 128 m rangées dans une planche (data/moguls.bin, tools/stitch.py), et un index qui dit laquelle couvre chaque carré
const BUMP := 1.2                # hauteur codée par la valeur 255
const PAGE := 128
var bumps: ImageTexture
var bump_index: ImageTexture
var _bd: PackedByteArray
var _bw := 0                     # largeur de la planche
var _bn := 0                     # pages par côté
var _bp: PackedInt32Array        # page de chaque carré, ou -1

func add_bumps(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ); _bn = int(2.0 * half) / PAGE; _bp.resize(_bn * _bn); _bp.fill(-1); var idx := PackedByteArray(); idx.resize(_bn * _bn)
	for i in f.get_32():
		var k := f.get_16(); k += f.get_16() * _bn; _bp[k] = i; idx[k] = i + 1
	var img := Image.new(); img.load_png_from_buffer(f.get_buffer(f.get_length() - f.get_position())); img.convert(Image.FORMAT_LA8)
	_bw = img.get_width(); _bd = img.get_data(); bumps = ImageTexture.create_from_image(img); bump_index = ImageTexture.create_from_image(Image.create_from_data(_bn, _bn, false, Image.FORMAT_R8, idx))

func _bump(x: float, z: float, ch: int) -> float:
	var fx := x - cx + half; var fz := z - cz + half
	if _bn == 0 or fx < 0.0 or fz < 0.0 or fx >= 2.0 * half or fz >= 2.0 * half: return 0.0
	var i := int(fx); var j := int(fz); var p := _bp[(j / PAGE) * _bn + i / PAGE]
	if p < 0: return 0.0
	var u := fx - i; var v := fz - j; var o := ((p / 16 * 130 + j % PAGE) * _bw + p % 16 * 130 + i % PAGE) * 2 + ch
	return lerpf(lerpf(_bd[o], _bd[o + 2], u), lerpf(_bd[o + _bw * 2], _bd[o + _bw * 2 + 2], u), v) / 255.0

## hauteur de la bosse seule (m), et présence d'un champ de bosses (0..1)
func bump(x: float, z: float) -> float: return _bump(x, z, 0) * BUMP
func bumpy(x: float, z: float) -> float: return _bump(x, z, 1)

func at(i: int, j: int) -> float:
	i = clampi(i, 0, n - 1)
	j = clampi(j, 0, n - 1)
	return data[j * n + i]

## interpolation bilinéaire (identique au filtrage de texture du rendu)
func height(x: float, z: float) -> float:
	var g := base(x, z) + _bump(x, z, 0) * BUMP
	return g if parc == null or not parc_box.has_point(Vector2(x, z)) else maxf(g, parc.h(x, z))
var parc: Parc                   # snowpark : ses tables font partie du sol
var parc_box := Rect2()

## relief sans les bosses
func base(x: float, z: float) -> float:
	var fx := (x - cx + half) / cell - 0.5
	var fz := (z - cz + half) / cell - 0.5
	var i := floori(fx)
	var j := floori(fz)
	var u := fx - i
	var v := fz - j
	if i >= 0 and j >= 0 and i < n - 1 and j < n - 1:      # à l'intérieur : lecture directe
		var o := j * n + i
		return (data[o] * (1.0 - u) + data[o + 1] * u) * (1.0 - v) + (data[o + n] * (1.0 - u) + data[o + n + 1] * u) * v
	var a := at(i, j) * (1.0 - u) + at(i + 1, j) * u
	var b := at(i, j + 1) * (1.0 - u) + at(i + 1, j + 1) * u
	return a * (1.0 - v) + b * v

func normal(x: float, z: float, step := 1.5) -> Vector3:
	if parc != null and parc_box.has_point(Vector2(x, z)):
		var e := parc.normal(x, z, base(x, z))
		if e != Vector3.ZERO: return e
	var hl := height(x - step, z)
	var hr := height(x + step, z)
	var hd := height(x, z - step)
	var hu := height(x, z + step)
	return Vector3(hl - hr, 2.0 * step, hd - hu).normalized()

func base_normal(x: float, z: float, step := 1.5) -> Vector3:
	return Vector3(base(x - step, z) - base(x + step, z), 2.0 * step, base(x, z - step) - base(x, z + step)).normalized()

func inside(x: float, z: float, margin := 0.0) -> bool:
	return absf(x - cx) < half - margin and absf(z - cz) < half - margin

## distance au centre du carré, selon l'axe le plus éloigné (half = bord)
func reach(x: float, z: float) -> float: return maxf(absf(x - cx), absf(z - cz))
