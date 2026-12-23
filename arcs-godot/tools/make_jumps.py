"""Sauts naturels hors-piste : lèvres de neige soufflée, dans les couloirs en forêt et sur les pentes vierges, avec une réception dégagée.
Usage : python make_jumps.py data/  (après make_glades.py, avant bake_sun.py) -> data/sauts.json, relief ajouté à core_low.f32
Relançable : les sauts déjà posés (sauts.json) sont d'abord retirés du relief ; après make_lowpoly_terrain.py, effacer sauts.json."""
import numpy as np, json, os, sys, math
from PIL import Image
from scipy.ndimage import gaussian_filter, distance_transform_edt, maximum_filter
from scipy.spatial import cKDTree
d = sys.argv[-1]; N = 2048; P = lambda n: os.path.join(d, n); rng = np.random.default_rng(31)
h = np.fromfile(P("core_low.f32"), np.float32).reshape(N, N).astype(float)
def stamp(k, a, sign):
    """élan de 12 m qui se redresse, lèvre franche, le tout taillé en biais pour ne pas ressembler à un tremplin construit"""
    if k["lieu"] == "vagues":                                      # trois ondulations douces en travers de la piste
        j0, i0 = int((k["z"] + 2048) / 2), int((k["x"] + 2048) / 2); J, I = np.mgrid[max(0, j0 - 34):min(N, j0 + 35), max(0, i0 - 34):min(N, i0 + 35)]
        dx, dz = (I + .5) * 2 - 2048 - k["x"], (J + .5) * 2 - 2048 - k["z"]; f = (math.sin(k["yaw"]), math.cos(k["yaw"])); u = dx * f[0] + dz * f[1]; v = -dx * f[1] + dz * f[0]
        a[J, I] += sign * k["h"] * .5 * (1 - np.cos((u + 27) / 18 * 2 * np.pi)) * (np.abs(u) < 27) * np.clip((k["l"] - np.abs(v)) / 3.5, 0, 1); return
    j0, i0 = int((k["z"] + 2048) / 2), int((k["x"] + 2048) / 2); J, I = np.mgrid[max(0, j0 - 11):min(N, j0 + 12), max(0, i0 - 11):min(N, i0 + 12)]
    dx, dz = (I + .5) * 2 - 2048 - k["x"], (J + .5) * 2 - 2048 - k["z"]; f = (math.sin(k["yaw"]), math.cos(k["yaw"])); u = dx * f[0] + dz * f[1]; v = -dx * f[1] + dz * f[0]; u = u + v * k["biais"]
    prof = np.where(u < 0, np.clip((u + 12) / 12, 0, 1) ** 1.5, np.clip(1 - u / 2.4, 0, 1)); a[J, I] += sign * k["h"] * prof * np.clip((k["l"] + 1.8 - np.abs(v)) / 2.2, 0, 1)
if os.path.exists(P("sauts.json")):
    for k in json.load(open(P("sauts.json"))): stamp(k, h, -1)
m = np.asarray(Image.open(P("core_mask_low.png")).convert("RGBA")).astype(float) / 255; g = gaussian_filter(h, 4); sz, sx = np.gradient(g, 2.0)
gz, gx = np.gradient(h, 2.0); cliff = maximum_filter(np.hypot(gx, gz), 3) > .85; piste = distance_transform_edt(m[..., 0] < .06) * 2.0; bat = maximum_filter(m[..., 3], 11) > .06
mog = np.asarray(Image.open(P("moguls.bin")).convert("LA"))[::2, ::2, 1] > 20
T = np.concatenate([np.fromfile(P("forest.f32"), np.float32).reshape(-1, 3), np.fromfile(P("groves.f32"), np.float32).reshape(-1, 3)]); R = np.fromfile(P("rocks.f32"), np.float32).reshape(-1, 6); kt, kr = cKDTree(T[:, :2]), cKDTree(R[:, :2])
F = json.load(open(P("features.json"))); C = [np.array(c["pts"], float) for c in json.load(open(P("couloirs.json")))]
lift = np.concatenate([np.concatenate([np.linspace(a, b, max(2, int(np.hypot(*(np.array(b) - a)) / 8))) for a, b in zip(l["pts"], l["pts"][1:])]) for l in F["lifts"] if len(l["pts"]) > 1]); kl = cKDTree(lift)
def at(a, p): return a[int((p[1] + 2048) / 2), int((p[0] + 2048) / 2)]
def fit(p, f, room, lo, hi):
    """élan, vol et réception dégagés, en pente régulière"""
    line = [p + f * u for u in range(-18, 47, 3)]
    if any(np.abs(q).max() > 1900 or at(piste, q) < 5 or at(bat, q) or at(cliff, q) or at(mog, q) for q in line): return False
    z = np.array([at(h, q) for q in line]); s = -np.diff(z) / 3
    if not (lo < s[:6].mean() < hi and lo < s[6:14].mean() < hi and s.min() > .02 and s[14:].mean() > .12): return False
    if kt.query(line)[0].min() < room or min(kl.query(line)[0]) < 11: return False
    r, i = kr.query(line, k=4); return bool((r > 3.0 + R[i, 2]).all())
keep = []
def put(p, f, l, hh, kind):
    keep.append({"x": round(float(p[0]), 2), "z": round(float(p[1]), 2), "yaw": round(math.atan2(f[0], f[1]), 4), "h": round(hh, 2), "l": round(l, 2), "biais": round(float(rng.uniform(-.28, .28)), 2), "lieu": kind})
for c in C:                                                       # dans les couloirs : un ou deux, là où le tracé file droit
    q = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(c, axis=0).T))]); s = 45.0; n = 0
    while s < q[-1] - 50 and n < 2:
        a, b, e = (np.array([np.interp(s + o, q, c[:, k]) for k in (0, 1)]) for o in (-9, 0, 24)); f = (e - a) / np.hypot(*(e - a))
        if abs(np.dot(b - a, [-f[1], f[0]])) < 1.6 and fit(b, f, 2.6, .15, .6): put(b, f, 2.4, rng.uniform(1.0, 1.35), "foret"); n += 1; s += 130
        else: s += 6
nf = len(keep); axis = np.concatenate([np.array(p["pts"], float) for p in F["pistes"] if not p["area"]]); tries = 0
while len(keep) < nf + 45 and tries < 60000:                       # sur les pentes vierges, pas trop loin des pistes
    tries += 1; p = rng.uniform(-1880, 1880, 2); dp = at(piste, p)
    if not 12 < dp < 190 or not .24 < np.hypot(at(sx, p), at(sz, p)) < .62: continue
    f = -np.array([at(sx, p), at(sz, p)]); f /= np.hypot(*f)
    if any(np.hypot(k["x"] - p[0], k["z"] - p[1]) < 95 for k in keep) or not fit(p, f, 5.0, .2, .62): continue
    put(p, f, rng.uniform(2.8, 4.6), rng.uniform(1.2, 1.9), "pente")
# pistes sans tremplin : un petit saut sur le côté ou des ondulations, tous les 200 m environ
KICK = np.array([[k["x"], k["z"]] for k in json.load(open(P("kickers.json")))]); on = distance_transform_edt(m[..., 0] > .8) * 2.0; no = nv = 0
for name in json.load(open(P("zone.json")))["jumps"] if os.path.exists(P("zone.json")) else ("Route des Espagnols", "Gollet", "Combettes", "Bois de Saule", "Clapet", "Vers Arc 1800", "Lutins", "Violettes", "Arolles", "Les Granges", "Secret", "Muguet", "Clocheret", "Stade Vezaille", "Froide Fontaine", "Col des Frettes"):
    for p in F["pistes"]:
        if p["area"] or p["name"] != name: continue
        q = np.array(p["pts"], float); q = q[(np.abs(q) < 1900).all(1)]
        if len(q) < 2: continue
        if at(h, q[0]) < at(h, q[-1]): q = q[::-1]
        L = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))]); s = 80.0
        while s < L[-1] - 70:
            a, b, c, e = (np.array([np.interp(s + o, L, q[:, k]) for k in (0, 1)]) for o in (-27, 0, 14, 27)); f = (c - b) / max(1e-6, np.hypot(*(c - b))); w = np.array([-f[1], f[0]]); done = False
            far = np.hypot(*(KICK - b).T).min() > 55 and all(np.hypot(k["x"] - b[0], k["z"] - b[1]) > 55 for k in keep)
            if far and not any(at(mog, x) for x in (a, b, c, e)):
                side = 1 if (no + nv) % 2 else -1; g_ = b + w * side * min(8.0, max(3.6, at(on, b) - 4.6)); line = [g_ + f * u for u in range(-14, 26, 3)]; z = np.array([at(h, x) for x in line]); sl = -np.diff(z) / 3
                if (no <= nv or abs(np.dot(a - b, w)) > 2.2) and all(at(on, x) > 3.5 for x in line[2:9]) and .06 < sl[:5].mean() < .42 and .06 < sl[5:].mean() < .42 and min(kl.query(line)[0]) > 7 and kt.query(line)[0].min() > 4:
                    put(g_, f, 2.2, rng.uniform(.95, 1.25), "piste"); keep[-1]["biais"] = 0.0; no += 1; done = True
                elif max(abs(np.dot(a - b, w)), abs(np.dot(e - b, w))) < 2.5 and at(on, b) > 6 and (at(h, a) - at(h, e)) / 54 > .05 and min(kl.query([a, b, e])[0]) > 7:
                    put(b, (e - a) / np.hypot(*(e - a)), min(14.0, at(on, b) - 1), .42, "vagues"); nv += 1; done = True
            s += 190 * rng.uniform(.85, 1.2) if done else 9
for k in keep: stamp(k, h, 1)
h.astype(np.float32).tofile(P("core_low.f32")); json.dump(keep, open(P("sauts.json"), "w")); print(nf, "sauts en forêt,", len(keep) - nf - no - nv, "sur les pentes,", no, "petits tremplins et", nv, "séries de vagues sur les pistes")
