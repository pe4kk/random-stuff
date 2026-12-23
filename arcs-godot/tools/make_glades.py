"""Couloirs skiables dans la forêt : des lignes qui suivent la pente en serpentant, arbres décalés sur les bords.
Usage : python make_glades.py data/  (après place_rocks.py) -> data/forest.f32 (x, z, hauteur), data/couloirs.json ; retire de rocks.f32 les rochers posés dans un couloir"""
import numpy as np, json, os, sys, math
from PIL import Image
from scipy.ndimage import gaussian_filter, maximum_filter
from scipy.spatial import cKDTree
d = sys.argv[-1]; N = 2048; P = lambda n: os.path.join(d, n)
h = np.fromfile(P("core_low.f32"), np.float32).reshape(N, N); m = np.asarray(Image.open(P("core_mask_low.png")).convert("RGBA")).astype(float) / 255
gz, gx = np.gradient(h, 2.0); steep = np.hypot(gx, gz); g = gaussian_filter(h, 6); sz, sx = np.gradient(g, 2.0)
piste = maximum_filter(m[..., 0], 9) > .06; bat = maximum_filter(m[..., 3], 11) > .06; cliff = maximum_filter(steep, 5) > 1.05
T = np.fromfile(P("trees.f32"), np.float32).reshape(-1, 3); R = np.fromfile(P("rocks.f32"), np.float32).reshape(-1, 6); big = R[R[:, 2] > 2.2]; kt, kr = cKDTree(T[:, :2]), cKDTree(big[:, :2])
F = json.load(open(P("features.json"))); K = np.array([[k["x"], k["z"]] for k in json.load(open(P("kickers.json")))]); rng = np.random.default_rng(12)
lift = np.concatenate([np.concatenate([np.linspace(a, b, max(2, int(np.hypot(*(np.array(b) - a)) / 8))) for a, b in zip(l["pts"], l["pts"][1:])]) for l in F["lifts"] if len(l["pts"]) > 1]); kl = cKDTree(lift)
def ij(p): return int((p[1] + 2048) / 2), int((p[0] + 2048) / 2)
def trace(p, seed):
    r = np.random.default_rng(seed); ph = r.uniform(0, 6.28); lam = r.uniform(70, 110); amp = r.uniform(.45, .7); L = []; s = 0.; p = np.array(p, float); f = None
    while s < 750:
        j, i = ij(p)
        if not (40 < j < N - 40 and 40 < i < N - 40) or piste[j, i] or bat[j, i] or cliff[j, i]: break
        v = -np.array([sx[j, i], sz[j, i]]); n = np.hypot(*v)
        if n < .14 or kl.query(p)[0] < 11 or kr.query(p)[0] < 6.5: break
        v /= n; f = v if f is None else f * .85 + v * .15; f /= np.hypot(*f); a = amp * math.sin(ph + s / lam * 6.2832); q = np.array([f[0] * math.cos(a) - f[1] * math.sin(a), f[0] * math.sin(a) + f[1] * math.cos(a)]); L.append(p.copy()); p = p + q * 3; s += 3
    return np.array(L)
cand = []
for t in T[rng.permutation(len(T))[:9000]]:
    j, i = ij(t)
    if len(kt.query_ball_point(t[:2], 32)) < 11 or not .22 < np.hypot(sx[j, i], sz[j, i]) < .75: continue
    L = trace(t[:2], int(rng.integers(1e9)))
    if len(L) * 3 < 210: continue
    z = h[((L[:, 1] + 2048) / 2).astype(int), ((L[:, 0] + 2048) / 2).astype(int)]
    if (z[:-8] - z[8:]).min() < 24 * .13: continue          # jamais de replat : on ne s'arrête pas en forêt
    dens = np.mean([len(x) for x in kt.query_ball_point(L[::5], 25)])
    if dens < 5.5: continue
    end = L[-1] + (L[-1] - L[-4]) * 4; near = min(kt.query(L[0])[0], 9); jj, ii = ij(end); out = piste[max(0, jj - 14):jj + 15, max(0, ii - 14):ii + 15].any(); cand.append((dens * min(len(L) * 3, 600) * (1.5 if out else 1), L, dens, out))
cand.sort(key=lambda c: -c[0]); keep = []
for c in cand:
    if len(keep) < (json.load(open(P("zone.json")))["glades"] if os.path.exists(P("zone.json")) else 16) and all(cKDTree(k[1]).query(c[1])[0].min() > 42 for k in keep): keep.append(c)
X = T.copy(); wide = np.minimum(X[:, 2], 30) * .15; gone = np.zeros(len(T), bool); moved = 0
for _, L, dens, out in keep:
    k = cKDTree(L); w = 4.0 + 1.3 * np.sin(np.arange(len(L)) * .13 + L[0, 0])          # le couloir s'ouvre et se resserre
    dd, ii = k.query(X[:, :2]); inn = np.where((dd < w[ii] + wide) & ~gone)[0]
    for a in inn:
        c = L[ii[a]]; t = L[min(ii[a] + 1, len(L) - 1)] - L[max(ii[a] - 1, 0)]; n = np.array([-t[1], t[0]]) / max(1e-6, np.hypot(*t)); s = 1 if np.dot(X[a, :2] - c, n) >= 0 else -1; q = c + n * s * (w[ii[a]] + wide[a] + rng.uniform(.3, 3.0)); j, i = ij(q); e = np.hypot(*(X[:, :2] - q).T); e[a] = 9; e[gone] = 9
        if e.min() < 3.4 or piste[j, i] or bat[j, i] or k.query(q)[0] < 3.2 + wide[a]: gone[a] = True
        else: X[a, :2] = q; moved += 1
X = X[~gone]; X.astype(np.float32).tofile(P("forest.f32"))
bad = np.zeros(len(R), bool)
for _, L, *_ in keep: bad |= cKDTree(L).query(R[:, :2])[0] < 4.2 + R[:, 2] * .8
R[~bad].astype(np.float32).tofile(P("rocks.f32"))
alt = lambda p: float(h[ij(p)])
json.dump([{"pts": [[round(float(v), 1) for v in p] for p in L[::3]], "m": len(L) * 3, "deniv": round(alt(L[0]) - alt(L[-1])), "piste": bool(o)} for _, L, _, o in keep], open(P("couloirs.json"), "w"))
print(len(cand), "tracés possibles,", len(keep), "couloirs ;", moved, "arbres décalés,", int(gone.sum()), "retirés,", int(bad.sum()), "rochers retirés")
for _, L, dn, o in keep: print(L[0].round(), "->", L[-1].round(), len(L) * 3, "m, dénivelé", round(alt(L[0]) - alt(L[-1])), "pente °", round(math.degrees(math.atan((alt(L[0]) - alt(L[-1])) / (len(L) * 3)))), "densité", round(dn, 1), "rejoint une piste" if o else "")
