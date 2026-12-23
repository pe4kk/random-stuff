## Champ de hauteur régulier centré sur l'origine (X = est, Z = sud), lu depuis un fichier float32 brut.
class_name HeightField
extends RefCounted

var data: PackedFloat32Array
var n: int
var half: float
var cell: float
var texture: ImageTexture

func _init(path: String, size: int, half_size: float) -> void:
	n = size
	half = half_size
	cell = 2.0 * half / n
	var bytes := FileAccess.get_file_as_bytes(path)
	data = bytes.to_float32_array()
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, bytes)
	texture = ImageTexture.create_from_image(img)

# champs de bosses : relief ajouté à 1 m de résolution, valeurs aux mètres entiers comme les sommets du terrain affiché (data/moguls.bin, tools/make_moguls.py), seulement là où il y en a
const BUMP := 1.2                # hauteur codée par la valeur 255
var bumps: ImageTexture
var _bd: PackedByteArray
var _bn := 0
var _bz: PackedByteArray         # cases de 32 m qui contiennent des bosses

func add_bumps(path: String) -> void:
	var img := Image.new(); img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)); img.convert(Image.FORMAT_LA8)
	_bn = img.get_width(); _bd = img.get_data(); bumps = ImageTexture.create_from_image(img)
	_bz.resize(_bn / 32 * _bn / 32)
	for tj in _bn / 32:
		for ti in _bn / 32:
			for j in range(0, 32, 4):
				var o := ((tj * 32 + j) * _bn + ti * 32) * 2
				if _bz[tj * (_bn / 32) + ti] == 0 and _bd.slice(o, o + 64).count(0) < 64:
					for b in 9:
						var x := ti + b % 3 - 1; var z := tj + b / 3 - 1
						if x >= 0 and z >= 0 and x < _bn / 32 and z < _bn / 32: _bz[z * (_bn / 32) + x] = 1

func _bump(x: float, z: float, ch: int) -> float:
	if _bn == 0: return 0.0
	var fx := x + half; var fz := z + half
	if fx < 1.0 or fz < 1.0 or fx >= _bn - 1 or fz >= _bn - 1 or _bz[(int(fz) >> 5) * (_bn >> 5) + (int(fx) >> 5)] == 0: return 0.0
	var i := int(fx); var j := int(fz); var u := fx - i; var v := fz - j; var o := (j * _bn + i) * 2 + ch
	return lerpf(lerpf(_bd[o], _bd[o + 2], u), lerpf(_bd[o + _bn * 2], _bd[o + _bn * 2 + 2], u), v) / 255.0

## hauteur de la bosse seule (m), et présence d'un champ de bosses (0..1)
func bump(x: float, z: float) -> float: return _bump(x, z, 0) * BUMP
func bumpy(x: float, z: float) -> float: return _bump(x, z, 1)

func at(i: int, j: int) -> float:
	i = clampi(i, 0, n - 1)
	j = clampi(j, 0, n - 1)
	return data[j * n + i]

## interpolation bilinéaire (identique au filtrage de texture du rendu)
func height(x: float, z: float) -> float: return base(x, z) + _bump(x, z, 0) * BUMP

## relief sans les bosses
func base(x: float, z: float) -> float:
	var fx := (x + half) / cell - 0.5
	var fz := (z + half) / cell - 0.5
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
	var hl := height(x - step, z)
	var hr := height(x + step, z)
	var hd := height(x, z - step)
	var hu := height(x, z + step)
	return Vector3(hl - hr, 2.0 * step, hd - hu).normalized()

func base_normal(x: float, z: float, step := 1.5) -> Vector3:
	return Vector3(base(x - step, z) - base(x + step, z), 2.0 * step, base(x, z - step) - base(x, z + step)).normalized()

func inside(x: float, z: float, margin := 0.0) -> bool:
	return absf(x) < half - margin and absf(z) < half - margin
