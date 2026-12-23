#!/usr/bin/env python3
"""Grands itinéraires hors-piste, sauts naturels des secteurs vides et retouches du terrain assemblé.
Usage : make_itineraires.py data      (une seule fois, juste après stitch.py ; ensuite bake_sun.py)
- chaque itinéraire est la descente la plus agréable entre des points donnés (pente régulière, loin des parois, des forêts serrées et des remontées) ;
- là où le tracé remonte (gorge fermée), la neige comble le fond : couloir lisse de 12 m ; rochers, arbres et parois du couloir sont retirés ;
- écrit data/itineraires.json et complète data/sauts.json ; modifie core_low_*.f32, cliffs.bin, rocks.f32, forest.f32, features.json."""
import json, math, struct, sys, numpy as np
from scipy.ndimage import gaussian_filter, maximum_filter, distance_transform_edt, map_coordinates, binary_dilation
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree
from PIL import Image
D = sys.argv[1]; LO = -2048; rng = np.random.default_rng(5)
ROUTES = [("Face est de l'Aiguille Rouge", [(4040, 3120), (4480, 2500), (5110, 1985), (5700, 700)]), ("Grand Col – La Gurraz", [(3860, 4935), (5486, 3000), (5690, 640)]), ("Combe du Mont de la Gurraz", [(5560, 5180), (5850, 640)]),
    ("Glacier de Turia", [(3330, 5400), (1500, 5500)]), ("Col d'Entreporte", [(380, 4800), (-450, 5180), (-1040, 5150)]), ("Combe des Frettes", [(1010, 1560), (2360, 800)]),
    ("Bois de Planchamp", [(1450, -640), (3300, -1250), (4300, -1500)]), ("Forêt de Pierre Grosse", [(2800, -330), (4350, -1500)])]
GORGE = [(5493, 3230), (5492, 3150), (5494, 3104), (5499, 3066), (5492, 3040), (5490, 3024), (5484, 3000), (5491, 2972), (5498, 2940), (5502, 2908), (5492, 2880), (5481, 2840), (5494, 2822), (5508, 2800), (5524, 2768)]      # fond de la gorge de la Gurraz : ses parois se touchaient, on n'en sortait plus
H = np.zeros((4096, 4096))
for k in range(4): j, i = (k // 2) * 2048, (k % 2) * 2048; H[j:j + 2048, i:i + 2048] = np.fromfile(D + "/core_low_%d.f32" % k, "<f4").reshape(2048, 2048)
H0 = H.copy(); M = np.asarray(Image.open(D + "/core_mask_low.png").convert("RGBA")); T = np.fromfile(D + "/forest.f32", "<f4").reshape(-1, 3); R = np.fromfile(D + "/rocks.f32", "<f4").reshape(-1, 6); F = json.load(open(D + "/features.json"))
def bil(a, p, c=2.0): p = np.asarray(p, float); r = map_coordinates(a, [np.atleast_1d((p[..., 1] - LO) / c - .5), np.atleast_1d((p[..., 0] - LO) / c - .5)], order=1, mode="nearest"); return r if p.ndim > 1 else float(r[0])
raw = open(D + "/cliffs.bin", "rb"); C = []
for _ in range(struct.unpack("<I", raw.read(4))[0]):
    n = struct.unpack("<I", raw.read(4))[0]; o = np.array(struct.unpack("<3f", raw.read(12))); C.append([o, np.frombuffer(raw.read(n * 12), "<f4").reshape(-1, 3).astype(float) + o, np.frombuffer(raw.read(n * 12), "<f4").reshape(-1, 3)])
# ---- coût sur une grille de 8 m
n = 1024; G = gaussian_filter(H.reshape(n, 4, n, 4).mean((1, 3)), .8); cell = lambda q: np.clip(((np.asarray(q) - LO) / 8).astype(int), 0, n - 1)
wall = np.zeros((n, n), bool); c = cell(np.vstack([b[1].reshape(-1, 3, 3).mean(1)[:, [0, 2]] for b in C])); wall[c[:, 1], c[:, 0]] = True; dwall = distance_transform_edt(~wall) * 8
def dens(p, s): a = np.zeros((n, n)); k = cell(p); np.add.at(a, (k[:, 1], k[:, 0]), 1); return gaussian_filter(a, s)
wood = dens(T[:, :2], 1.0); big = R[R[:, 2] > 1.2]; stone = dens(big[:, :2], .8); town = maximum_filter(M[..., 3].reshape(n, 4, n, 4).max((1, 3)), 3) > 60; run = M[..., 0].reshape(n, 4, n, 4).max((1, 3)) > 128
lift = [np.array(l["pts"], float) for l in F["lifts"]]; lp = np.vstack([np.linspace(a, b, max(2, int(np.hypot(*(b - a)) / 4))) for l in lift for a, b in zip(l, l[1:])]); kl = np.ones((n, n), bool); c = cell(lp); kl[c[:, 1], c[:, 0]] = False; dl = distance_transform_edt(kl) * 8
base = 1 + 26 * np.exp(-dwall / 9) + 5.0 * wood + 9 * stone + 40 * town + 1.6 * run + 2.0 * (dl < 14); e = 10; base[:e] = base[-e - 5:] = 900; base[:, :e] = base[:, -e - 5:] = 900
ids = np.arange(n * n).reshape(n, n); I, J, W = [], [], []
for dz, dx in [(a, b) for a in range(-2, 3) for b in range(-2, 3) if math.gcd(a, b) == 1]:
    a = (slice(max(0, -dz), n - max(0, dz)), slice(max(0, -dx), n - max(0, dx))); b = (slice(max(0, dz), n - max(0, -dz)), slice(max(0, dx), n - max(0, -dx))); L = 8 * math.hypot(dz, dx); s = (G[a] - G[b]) / L
    w = L * (.5 * (base[a] + base[b]) + np.where(s < .10, (.10 - s) * 9, 0) + np.where(s < 0, 1.5 - s * 70, 0) + np.where(s > .55, (s - .55) * 14, 0)); I.append(ids[a].ravel()); J.append(ids[b].ravel()); W.append(w.ravel())
A = coo_matrix((np.concatenate(W), (np.concatenate(I), np.concatenate(J))), shape=(n * n, n * n)).tocsr(); out = []; YY, XX = np.mgrid[0:4096, 0:4096]
def even(p, st): s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))]); t = np.arange(0, s[-1], st); return np.stack([np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])], 1)
fill = 0
for name, pts in ROUTES + [("", GORGE)]:
    path = list(pts) if not name else []; W0, W1 = (26, 17) if name else (13, 7)
    for a, b in (zip(pts, pts[1:]) if name else []):
        ca, cb = cell(a), cell(b); src = ids[ca[1], ca[0]]; dst = ids[cb[1], cb[0]]; _, pred = dijkstra(A, indices=src, return_predecessors=True); q = [dst]
        while q[-1] != src: q.append(pred[q[-1]])
        path += [(LO + 8 * (v % n) + 4, LO + 8 * (v // n) + 4) for v in q[::-1]][1 if path else 0:]
    p = even(np.array(path, float), 6)
    for ax in (0, 1): u = np.pad(p[:, ax], 24, mode="reflect", reflect_type="odd"); p[:, ax] = gaussian_filter(u, 6.5 if name else 1.2)[24:-24]
    p = even(p, 6); y = bil(gaussian_filter(H, 1.5), p)
    # profil voulu : descend toujours d'au moins 4 % (on ne comble que ce qui bloque)
    want = y.copy()
    for k in range(len(want) - 2, -1, -1): want[k] = max(want[k], want[k + 1] + .42)
    up = want - y; upn = int((up > .5).sum()) * 6; far = cKDTree(np.vstack([v[1].reshape(-1, 3, 3).mean(1)[:, [0, 2]] for v in C])).query(p)[0]; fix = np.ones(len(p), bool) if not name else binary_dilation(up > .5, iterations=5) | binary_dilation(far < 12, iterations=2)
    if fix.any():                                                  # couloir lisse là où ça remonte ou que la paroi serre
        t = gaussian_filter(want, 2.0); lab = np.flatnonzero(fix); x0, z0 = p[lab].min(0) - 40; x1, z1 = p[lab].max(0) + 40; sl = (slice(max(0, int((z0 - LO) / 2)), min(4096, int((z1 - LO) / 2))), slice(max(0, int((x0 - LO) / 2)), min(4096, int((x1 - LO) / 2)))); fine = even(p, 1.0); f_ = np.interp(np.arange(len(fine)), np.arange(len(p)) * 6, fix.astype(float)); ty = np.interp(np.arange(len(fine)), np.arange(len(p)) * 6, t)
        q = np.stack([LO + 2 * XX[sl] + 1, LO + 2 * YY[sl] + 1], -1).astype(float); dd, ii = cKDTree(fine).query(q, distance_upper_bound=34); ok = np.isfinite(dd); ii = np.where(ok, ii, 0); k = np.clip((W0 - np.where(ok, dd, 99)) / W1, 0, 1); k = k * k * (3 - 2 * k) * f_[ii]; new = H[sl] * (1 - k) + ty[ii] * k; H[sl] = new; fill += int(fix.sum()) * 6
    s = -np.diff(bil(H, p)) / 6; w = bil(wood, p, 8.0); print("%-32s %5d m  %4d m de dénivelé, pente %.2f (max %.2f), montées %d m, tronçons repris %d m (dont montées %d), sapins < 4 m : %d" % (name, len(p) * 6, bil(H, p[0]) - bil(H, p[-1]), s.mean(), s.max(), (s < 0).sum() * 6, fix.sum() * 6, upn, (cKDTree(p).query(T[:, :2])[0] < 4).sum()))
    if not name: gorge = even(p, 2.0); continue
    out.append({"nom": name, "pts": np.round(p[::2], 1).tolist(), "m": len(p) * 6, "deniv": int(round(float(bil(H, p[0]) - bil(H, p[-1]))))})
axis = cKDTree(np.vstack([even(np.array(o["pts"]), 2.0) for o in out])); axis = cKDTree(np.vstack([axis.data, gorge]))
# ---- couloir dégagé : parois, rochers, sapins ; les trous sont rebouchés par la fin de liste, pour que chaque sapin garde son numéro
dH = H - H0; gone = 0; blocks = []
for o, v, nr in C:
    keep = np.repeat(axis.query(v.reshape(-1, 3, 3)[:, :, [0, 2]].reshape(-1, 2))[0].reshape(-1, 3).min(1) > 9.5, 3); gone += (~keep).sum() // 3; v = v[keep]; nr = nr[keep]
    if len(v): v = v.copy(); v[:, 1] += bil(dH, v[:, [0, 2]]); blocks.append(struct.pack("<I3f", len(v), *o) + (v - o).astype("<f4").tobytes() + nr.astype("<f4").tobytes())
def drop(a, bad):
    n = len(a) - int(bad.sum()); hole = np.flatnonzero(bad[:n]); a = a.copy(); a[hole] = a[n:][~bad[n:]]; return a[:n]
# haute montagne (au-dessus de 2 350 m, hors du vieux secteur d'Arc 1600) : les blocs semés partout se rassemblent en éperons qui suivent la pente, séparés par des couloirs lisses
gs = gaussian_filter(H.reshape(n, 4, n, 4).mean((1, 3)), 9); gz_, gx_ = np.gradient(gs, 8.0); hr = bil(gs, R[:, :2], 8.0); dx_, dz_ = bil(gx_, R[:, :2], 8.0), bil(gz_, R[:, :2], 8.0); gl = np.hypot(dx_, dz_) + 1e-6
def vn(u, v, s):      # bruit lissé
    a = np.random.default_rng(s).random((256, 256)); i, j = np.floor(u).astype(int), np.floor(v).astype(int); f, g_ = u - i, v - j; f, g_ = f * f * (3 - 2 * f), g_ * g_ * (3 - 2 * g_); q = lambda x, y: a[x % 256, y % 256]; return (q(i, j) * (1 - f) + q(i + 1, j) * f) * (1 - g_) + (q(i, j + 1) * (1 - f) + q(i + 1, j + 1) * f) * g_
rel = gaussian_filter(H.reshape(n, 4, n, 4).mean((1, 3)), 2) - gaussian_filter(H.reshape(n, 4, n, 4).mean((1, 3)), 10); conv = bil(rel, R[:, :2], 8.0)      # bosse ou creux du vrai relief : les éperons vont sur les bosses
rib = conv / 3.0 + (vn(R[:, 0] / 46, R[:, 1] / 46, 3) - .5) * 1.5 + (vn(R[:, 0] / 130, R[:, 1] / 130, 4) - .5) * 1.0; new_ = (R[:, 0] > 1990) | (R[:, 1] > 1990); high = new_ & (hr > 2350) & (gl > .18); lone_ = high & (rib < .10); big_ = high & (rib > .30) & (R[:, 2] > 1.4)
far_ = distance_transform_edt(M[..., 0] < 16) * 2.0; jm = [(k["x"] + math.sin(k["yaw"]) * u, k["z"] + math.cos(k["yaw"]) * u) for k in json.load(open(D + "/sauts.json")) + json.load(open(D + "/kickers.json")) for u in range(-18, 50, 6)]
free_ = np.minimum(np.minimum(bil(far_, R[big_, :2]) - 3, cKDTree(jm).query(R[big_, :2])[0] - 5), bil(dl, R[big_, :2], 8.0) - 6)      # un bloc grossi ne mord ni sur une piste, ni sur un saut, ni sous une remontée
R = R.copy(); R[big_, 2] = np.maximum(R[big_, 2], np.minimum(np.minimum(R[big_, 2] * (1.35 + .75 * np.clip(rib[big_] - .3, 0, 1)), 8.5), free_ / 1.3)); drop_ = lone_ & ((R[:, 2] < 5.5) | (rib < -.25)); print("haute montagne : %d blocs, %d retirés, %d grossis" % (high.sum(), drop_.sum(), big_.sum())); R = drop(R, drop_)
runs = cKDTree(np.vstack([even(np.array(p["pts"], float), 2.0) for p in F["pistes"] if not p["area"] and len(p["pts"]) > 1 and np.hypot(*np.diff(np.array(p["pts"], float), axis=0).T).sum() > 4]))
br = (axis.query(R[:, :2])[0] < R[:, 2] + 6.5) | (runs.query(R[:, :2])[0] < R[:, 2] + 3.5); bt = axis.query(T[:, :2])[0] < 4.6; print("retirés :", gone, "faces de paroi,", br.sum(), "rochers,", bt.sum(), "sapins"); R = drop(R, br); T = drop(T, bt)
# petites cabanes posées en plein milieu d'une piste (hors gares : loin des bouts du tracé et des remontées)
def mid(b):
    q = np.array(b["pts"], float); c = q.mean(0); a = .5 * abs(np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1)))
    if b["h"] > 5 or a > 70 or dl[tuple(cell(c)[::-1])] < 25: return False
    for p in F["pistes"]:
        if p["area"] or not p["name"]: continue
        l = np.array(p["pts"], float); e_ = even(l, 1.0)
        if len(e_) > 60 and np.hypot(*(e_[25:-25] - c).T).min() < 4: print("cabane retirée", p["name"], c.round()); return True
    return False
F["buildings"] = [b for b in F["buildings"] if not mid(b) and b["pts"][0] != [-212.37, 3172.41]]      # et une cabane posée sur la lèvre d'un saut (Petit Renard)
# ---- sauts naturels : sur les itinéraires, dans les secteurs où il n'y a rien, et sur les noires qui n'en avaient pas
J_ = json.load(open(D + "/sauts.json")); K = J_ + json.load(open(D + "/kickers.json")); new = []; g = gaussian_filter(H, 4); sz, sx = np.gradient(g, 2.0); wallk = cKDTree(np.vstack([b[1].reshape(-1, 3, 3).mean(1)[:, [0, 2]] for b in C])); kt, kr = cKDTree(T[:, :2]), cKDTree(R[:, :2]); kp = cKDTree(lp); piste = distance_transform_edt(M[..., 0] < 16) * 2.0; on = distance_transform_edt(M[..., 0] > 204) * 2.0; bat = maximum_filter(M[..., 3], 11) > 15
ix = lambda a, q: a[np.clip(((np.asarray(q)[..., 1] - LO) / 2).astype(int), 0, 4095), np.clip(((np.asarray(q)[..., 0] - LO) / 2).astype(int), 0, 4095)]
def fit(p, f, room, lo, hi, off=True):
    q = p + f * np.arange(-18, 47, 3)[:, None]
    if q.min() < -1900 or q.max() > 5950 or ix(bat, q).any() or (off and ix(piste, q).min() < 5): return False
    s = -np.diff(ix(H, q)) / 3
    if not (lo < s[:6].mean() < hi and lo < s[6:14].mean() < hi and s.min() > .02 and s[14:].mean() > .12): return False
    if kt.query(q)[0].min() < room or kp.query(q)[0].min() < 11 or wallk.query(q)[0].min() < 9: return False
    r, i = kr.query(q, k=4); return bool((r > 3 + R[i, 2]).all())
def clear(p, d): return all(math.hypot(k["x"] - p[0], k["z"] - p[1]) > d for k in K + new)
def put(p, f, l, hh, kind, b=.28): new.append({"x": round(float(p[0]), 2), "z": round(float(p[1]), 2), "yaw": round(math.atan2(f[0], f[1]), 4), "h": round(float(hh), 2), "l": round(float(l), 2), "biais": round(float(rng.uniform(-b, b)), 2), "lieu": kind})
cnt = {}
for r in out:
    q = even(np.array(r["pts"]), 1.0); s = 70; k0 = len(new)
    while s < len(q) - 60:
        a, b, c = q[s - 12], q[s], q[s + 24]; f = (c - b) / np.hypot(*(c - b)); w = np.array([-f[1], f[0]]); ok = False
        if abs(np.dot(b - a, w)) < 2.5:
            for side in (0, 5, -5, 9, -9):
                p = b + w * side
                if clear(p, 110) and fit(p, f, 3.0, .15, .6): put(p, f, 3.4, rng.uniform(1.1, 1.7), "itineraire"); ok = True; break
        s += 170 if ok else 7
    cnt[r["nom"]] = len(new) - k0
print(cnt); k0 = len(new); P = np.array([[k["x"], k["z"]] for k in K + new]); full = np.zeros((32, 32), int); np.add.at(full, (((P[:, 1] - LO) / 256).astype(int).clip(0, 31), ((P[:, 0] - LO) / 256).astype(int).clip(0, 31)), 1)
for cz, cx in np.argwhere(full == 0):
    for _ in range(500):
        p = LO + 256 * np.array([cx, cz]) + rng.uniform(0, 256, 2); f = -np.array([ix(sx, p), ix(sz, p)]); sl = np.hypot(*f)
        if not .24 < sl < .62: continue
        f /= sl
        if clear(p, 95) and fit(p, f, 4.2, .2, .62): put(p, f, rng.uniform(2.8, 4.6), rng.uniform(1.2, 1.9), "pente"); break
print("sauts dans les cases vides", len(new) - k0, "sur", (full == 0).sum())
for name in ("Droset", "Robert Blanc", "Varet", "Route des Lys", "Villaroger", "Belette", "Grand Renard"):
    k0 = len(new)
    for p in F["pistes"]:
        if p["area"] or p["name"] != name or p.get("bosses"): continue
        q = even(np.array(p["pts"], float), 1.0)
        if len(q) < 160: continue
        if bil(H, q[0]) < bil(H, q[-1]): q = q[::-1]
        s = 80
        while s < len(q) - 60:
            a, b, c = q[s - 12], q[s], q[s + 14]; f = (c - b) / np.hypot(*(c - b)); w = np.array([-f[1], f[0]]); ok = False
            for side in (1, -1):
                g_ = b + w * side * min(8.0, max(3.6, float(ix(on, b)) - 4.6)); l = g_ + f * np.arange(-14, 26, 3)[:, None]; sl = -np.diff(ix(H, l)) / 3
                if clear(g_, 60) and ix(on, l[2:9]).min() > 3.5 and .06 < sl[:5].mean() < .5 and .06 < sl[5:].mean() < .5 and kp.query(l)[0].min() > 7 and kt.query(l)[0].min() > 4 and wallk.query(l)[0].min() > 8: put(g_, f, 2.2, rng.uniform(.95, 1.25), "piste", 0); ok = True; break
            s += 210 if ok else 9
    print(name, len(new) - k0, end="  ")
for k in new:      # même lèvre que make_jumps.py
    j0, i0 = int((k["z"] - LO) / 2), int((k["x"] - LO) / 2); jj, ii = np.mgrid[j0 - 11:j0 + 12, i0 - 11:i0 + 12]; dx, dz = ii * 2 + 1 + LO - k["x"], jj * 2 + 1 + LO - k["z"]; f = (math.sin(k["yaw"]), math.cos(k["yaw"])); u = dx * f[0] + dz * f[1]; v = -dx * f[1] + dz * f[0]; u = u + v * k["biais"]
    H[jj, ii] += k["h"] * np.where(u < 0, np.clip((u + 12) / 12, 0, 1) ** 1.5, np.clip(1 - u / 2.4, 0, 1)) * np.clip((k["l"] + 1.8 - np.abs(v)) / 2.2, 0, 1)
print("\nsauts ajoutés", len(new), "; relief changé sur", int((np.abs(H - H0) > .02).sum() * 4), "m2")
H = np.where(np.abs(H - H0) > .002, np.round(H * 1024) / 1024, H0)
for k in range(4): j, i = (k // 2) * 2048, (k % 2) * 2048; H[j:j + 2048, i:i + 2048].astype("<f4").tofile(D + "/core_low_%d.f32" % k)
open(D + "/cliffs.bin", "wb").write(struct.pack("<I", len(blocks)) + b"".join(blocks)); R.astype("<f4").tofile(D + "/rocks.f32"); T.astype("<f4").tofile(D + "/forest.f32")
dump = lambda v, f: json.dump(v, open(D + "/" + f, "w"), separators=(",", ":"), ensure_ascii=False); dump(J_ + new, "sauts.json"); dump(F, "features.json"); dump(out, "itineraires.json")
