"""Place les rochers à facettes là où le relief IGN est vraiment rocheux (pentes raides), hors des pistes, bâtiments et arbres.
Usage : python place_rocks.py data/   -> data/rocks.f32 : x, z, rayon, cap, inclinaison, type"""
import numpy as np, sys, os, json, math
from PIL import Image
d = sys.argv[-1]; N = 2048
h = np.fromfile(os.path.join(d, "core_low.f32"), np.float32).reshape(N, N); m = np.asarray(Image.open(os.path.join(d, "core_mask_low.png")).convert("RGBA")).astype(float) / 255
gz, gx = np.gradient(h, 2.0); slope = 1 - 1 / np.sqrt(1 + gx ** 2 + gz ** 2)
def grow(a, r):
    for ax in (0, 1):
        o = a.copy()
        for k in range(1, r + 1): o = np.maximum(o, np.maximum(np.roll(a, k, ax), np.roll(a, -k, ax)))
        a = o
    return a
steep = slope.copy(); near = grow((slope > 0.33).astype(float), 10)
ZONE = json.load(open(os.path.join(d, "zone.json"))) if os.path.exists(os.path.join(d, "zone.json")) else {}      # réglages propres à une zone (tools/zones.py)
rng = np.random.default_rng(ZONE.get("seed", 4)); out = []
def scatter(step, cond, rmin, rmax, clear):
    block = np.maximum(grow(m[..., 0], clear), grow(m[..., 3], clear)); g = np.arange(-2000, 2000, step)
    X, Z = np.meshgrid(g, g); X = X + rng.uniform(-.45, .45, X.shape) * step; Z = Z + rng.uniform(-.45, .45, Z.shape) * step
    I = np.clip(((X + 2048) / 2).astype(int), 0, N - 1); J = np.clip(((Z + 2048) / 2).astype(int), 0, N - 1)
    ok = cond(J, I, rng.random(X.shape)) & (block[J, I] < 0.06); n = ok.sum()
    r = rmin + (rmax - rmin) * rng.random(n) ** 2 ; r *= 0.75 + 1.1 * np.clip((slope[J, I][ok] - 0.25) / 0.25, 0, 1) if rmax > 4 else 1
    out.append(np.stack([X[ok], Z[ok], r, rng.uniform(0, 6.283, n), rng.uniform(-.25, .25, n), rng.integers(0, 4, n)], 1)); print("rochers", n)
scatter(9.5, lambda j, i, q: (steep[j, i] > 0.30) & (q < 0.8), 3.0, 8.0, 6)              # aiguilles et dalles des barres rocheuses
scatter(12, lambda j, i, q: (near[j, i] > 0) & (steep[j, i] < 0.30) & (q < 0.20), 0.8, 2.6, 4)   # éboulis au pied
scatter(26, lambda j, i, q: (m[j, i, 1] < 0.5) & (q < 0.22), 0.8, 3.0, 4)               # blocs isolés
# portes de rochers : deux blocs face à face au bord de la piste, de loin en loin
for p in json.load(open(os.path.join(d, "features.json")))["pistes"]:
    if p["area"] or p["name"] not in ZONE.get("waves", ("Belvédère", "Cachette", "Mont-Blanc")): continue
    q = np.array(p["pts"], float); q = q[(np.abs(q) < 1950).all(1)]
    if len(q) < 2: continue
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); at = lambda s: np.array([np.interp(s, L, q[:, k]) for k in (0, 1)])
    for s in np.arange(130, L[-1] - 60, 260):
        t = at(s + 5) - at(s - 5); t /= max(1e-6, np.linalg.norm(t)); w = np.array([-t[1], t[0]]); pts = []
        for sd in (-1, 1):
            for off, rad in ((21.5, 4.6), (27.0, 3.4), (24.0, 2.2)):
                c = at(s) + w * sd * (off + rng.uniform(-.6, .6)) + t * rng.uniform(-5, 5) * (off != 21.5); j, i = int((c[1] + 2048) / 2), int((c[0] + 2048) / 2)
                if m[j, i, 0] < 0.5 and grow(m[max(0, j - 6):j + 7, max(0, i - 6):i + 7, 3], 1).max() < 0.05: pts.append([c[0], c[1], rad * rng.uniform(.85, 1.15), rng.uniform(0, 6.28), rng.uniform(-.15, .15), rng.integers(0, 4)])
        if pts: out.append(np.array(pts))
# trois passages étroits (~16 m) sur Belvédère, loin des tremplins
kick = json.load(open(os.path.join(d, "kickers.json"))); narrow = 0
for p in json.load(open(os.path.join(d, "features.json")))["pistes"]:
    if p["area"] or p["name"] != ZONE.get("narrow", "Belvédère"): continue
    q = np.array(p["pts"], float); q = q[(np.abs(q) < 1950).all(1)]
    if len(q) < 2: continue
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); at = lambda s: np.array([np.interp(s, L, q[:, k]) for k in (0, 1)]); s = 160.0
    while s < L[-1] - 80 and narrow < 5:
        c = at(s); t = at(s + 12) - at(s - 12); t /= max(1e-6, np.linalg.norm(t)); w = np.array([-t[1], t[0]])
        straight = np.dot((at(s + 30) - c) / 30, t) > .97 and np.dot((c - at(s - 30)) / 30, t) > .97
        if straight and all((np.hypot(c[0] - k["x"], c[1] - k["z"]) > 45) for k in kick):
            out.append(np.array([[*(c + w * sd * o + t * u), r, rng.uniform(0, 6.28), rng.uniform(-.1, .1), rng.integers(0, 4)] for sd in (-1, 1) for o, r, u in ((10.6, 3.5, 0), (15.5, 4.4, rng.uniform(-3, 3)), (12.5, 1.8, rng.uniform(4, 6)))])); narrow += 1; s += 300
        else: s += 12
print(narrow, "passages étroits")
# un rocher ne pousse jamais seul : deux moyens et quatre petits, penchés dans le même sens
def free(x, z): j, i = int((z + 2048) / 2), int((x + 2048) / 2); return 8 < j < N - 9 and 8 < i < N - 9 and m[j - 4:j + 5, i - 4:i + 5, 0].max() < .06 and m[j - 3:j + 4, i - 3:i + 4, 3].max() < .06
iso = out[2]; fam = []
for x, z, r, a, t, _ in iso:
    for k in range(6):
        q = r * (rng.uniform(.45, .65) if k < 2 else rng.uniform(.16, .30)); b = rng.uniform(0, 6.28); e = r * (rng.uniform(1.0, 1.5) if k < 2 else rng.uniform(1.3, 2.6)); u, v = x + math.cos(b) * e, z + math.sin(b) * e
        if free(u, v): fam.append([u, v, q, a + rng.uniform(-.3, .3), t, rng.integers(0, 4)])
out.append(np.array(fam)); print(len(fam), "compagnons")
np.concatenate(out).astype(np.float32).tofile(os.path.join(d, "rocks.f32"))
def place_group(c, t, w, big):
    g = [[*c, big, 0.]] + [[*(c + t * u + w * v), big * k, 0.] for u, v, k in ((big * 1.3, big * .3, .62), (-big * 1.2, big * .5, .5), (big * .5, -big * .9, .28), (-big * .6, -big * .9, .22))]
    a = rng.uniform(0, 6.28); return [[x, z, q, a + rng.uniform(-.25, .25), rng.uniform(-.08, .08), rng.integers(0, 4)] for x, z, q, _ in g if free(x, z)]
# bosquets d'altitude, côté soleil couchant : leurs ombres rayent les longues pentes nues
T = np.fromfile(os.path.join(d, "trees.f32"), np.float32).reshape(-1, 3); F = json.load(open(os.path.join(d, "features.json"))); trees = []; spots = []
lifts = np.vstack([np.array([np.linspace(l["pts"][i], l["pts"][i + 1], 40) for i in range(len(l["pts"]) - 1)]).reshape(-1, 2) for l in F["lifts"]])
for p in F["pistes"]:
    if p["area"] or p["name"] not in ZONE.get("waves", ("Belvédère", "Cachette", "Mont-Blanc")): continue
    q = np.array(p["pts"], float); q = q[(np.abs(q) < 1900).all(1)]
    if len(q) < 2: continue
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); at = lambda s: np.array([np.interp(s, L, q[:, k]) for k in (0, 1)])
    for s in np.arange(60, L[-1] - 40, 20):
        t = at(s + 5) - at(s - 5); t /= max(1e-6, np.linalg.norm(t)); w = np.array([-t[1], t[0]]); w *= np.sign(w @ np.array([-.94, .34])); c = at(s) + w * 33
        y = h[int((c[1] + 2048) / 2), int((c[0] + 2048) / 2)]
        if abs(w @ np.array([-.94, .34])) < .45 or y > 2290 or np.hypot(*(T[:, :2] - c).T).min() < 14 or any(np.hypot(*(c - o)) < 130 for o in spots) or np.hypot(*(lifts - c).T).min() < 26: continue
        g = []
        for k in range(rng.integers(5, 10)):
            v = c + w * rng.uniform(-5, 14) + t * rng.normal(0, 8)
            if free(*v) and all(np.hypot(v[0] - e[0], v[1] - e[1]) > 2.6 for e in g): g.append([*v, rng.uniform(6, 15)])
        if len(g) > 3: trees += g; spots.append(c)
# le cadre : tous les 170 m, alternés gauche et droite, un bosquet serré ou une barre rocheuse trapue près du bord
bars = []; side = 1
for p in F["pistes"]:
    if p["area"] or p["name"] not in ZONE.get("waves", ("Belvédère", "Cachette")): continue
    q = np.array(p["pts"], float); q = q[(np.abs(q) < 1900).all(1)]
    if len(q) < 2: continue
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); at = lambda s: np.array([np.interp(s, L, q[:, k]) for k in (0, 1)]); k = 0; s = 70.0
    while s < L[-1] - 50:
        t = at(s + 5) - at(s - 5); t /= max(1e-6, np.linalg.norm(t)); w = np.array([-t[1], t[0]]) * side; c = at(s) + w * 32; y = h[int((c[1] + 2048) / 2), int((c[0] + 2048) / 2)]
        if not free(*c) or np.hypot(*(lifts - c).T).min() < 22 or np.hypot(*(T[:, :2] - c).T).min() < 12 or any(np.hypot(c[0] - e["x"], c[1] - e["z"]) < 24 for e in kick) or any(np.hypot(*(c - o)) < 45 for o in spots): s += 12; continue
        if k % 2 == 0 or y > 2280: bars += place_group(c, t, w, rng.uniform(3.2, 4.8))
        else:
            g = []
            for _ in range(8):
                v = c + w * rng.uniform(-2, 9) + t * rng.normal(0, 6)
                if free(*v) and all(np.hypot(v[0] - e[0], v[1] - e[1]) > 2.4 for e in g): g.append([*v, rng.uniform(7, 16)])
            trees += g
        spots.append(c); k += 1; side = -side; s += 95 if p["name"] == "Cachette" else 150
R0 = np.fromfile(os.path.join(d, "rocks.f32"), np.float32).reshape(-1, 6); np.vstack([R0, np.array(bars, np.float32)]).tofile(os.path.join(d, "rocks.f32")); print(len(bars), "rochers de cadre")
R1 = np.fromfile(os.path.join(d, "rocks.f32"), np.float32).reshape(-1, 6); from scipy.spatial import cKDTree; dd, _ = cKDTree(T[:, :2]).query(R1[:, :2]); keep = dd > np.minimum(R1[:, 2], 12) * .9; R1 = R1[keep]; R1.astype(np.float32).tofile(os.path.join(d, "rocks.f32")); print((~keep).sum(), "rochers retirés sous un sapin,", len(R1), "restants"); trees = [t for t in trees if (np.hypot(R1[:, 0] - t[0], R1[:, 1] - t[1]) > R1[:, 2] * 1.25 + .6).all()]        # jamais un sapin planté dans un bloc
np.array(trees, np.float32).tofile(os.path.join(d, "groves.f32")); print(len(spots), "bosquets,", len(trees), "sapins")
