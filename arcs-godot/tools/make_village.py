#!/usr/bin/env python3
"""Vie de la station : lampadaires, râteliers à skis, tables de terrasse, bonshommes de neige et gens arrêtés. Usage : make_village.py data
Écrit data/village.json : listes de [x, z, cap]. À lancer avant bake_glow.py (les lampes éclairent la neige au crépuscule)."""
import sys, json, math, numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, map_coordinates
D = sys.argv[1]; F = json.load(open(D + "/features.json")); rng = np.random.default_rng(4)
M = np.asarray(Image.open(D + "/core_mask_low.png").convert("RGBA")).astype(float) / 255; n = M.shape[0]; px = 4096 / n
H = np.fromfile(D + "/core_low.f32", "<f4"); hn = int(round(math.sqrt(H.size))); H = H.reshape(hn, hn)
gz, gx = np.gradient(H, 4096 / hn); SL = np.hypot(gx, gz)
db = distance_transform_edt(M[..., 3] < .5) * px; T = np.vstack([np.fromfile(D + f, "<f4").reshape(-1, k)[:, :3] for f, k in (("/forest.f32", 3), ("/groves.f32", 3), ("/rocks.f32", 6))]); tg = {}
for x, z, h in T: tg.setdefault((int(x // 4), int(z // 4)), []).append((x, z))
at = lambda A, x, z: float(map_coordinates(A, [[(z + 2048) / 4096 * A.shape[0] - .5], [(x + 2048) / 4096 * A.shape[1] - .5]], order=1, mode="nearest")[0])
def tree(x, z, r): return any(math.hypot(a - x, b - z) < r for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b in tg.get((int(x // 4) + i, int(z // 4) + j), ()))
segs = [(a, b) for p in F["pistes"] if not p.get("area") for a, b in zip(p["pts"], p["pts"][1:])]
P = np.array([(*a[:2], *b[:2]) for a, b in segs if max(abs(a[0]), abs(a[1])) < 2100]); LP = np.array([(*a[:2], *b[:2]) for l in F["lifts"] for a, b in zip(l["pts"], l["pts"][1:])])
def dseg(S, x, z): d = S[:, 2:] - S[:, :2]; w = np.array([x, z]) - S[:, :2]; u = np.clip((w * d).sum(1) / np.maximum(1e-6, (d * d).sum(1)), 0, 1); return np.hypot(*(w - d * u[:, None]).T).min()
out = {k: [] for k in ("lampes", "rateliers", "tables", "bonshommes", "gens")}; used = []
def free(x, z, r, steep=.22, axis=9.0):
    return max(abs(x), abs(z)) < 1960 and at(SL, x, z) < steep and at(db, x, z) > 1.6 and not tree(x, z, 2.2) and (at(M[..., 0], x, z) < .3 or at(db, x, z) < 9) and dseg(P, x, z) > axis and dseg(LP, x, z) > 5.5 and all(math.hypot(a - x, b - z) > max(r, q) for a, b, q in used)
def put(k, x, z, yaw, r): out[k].append([round(x, 2), round(z, 2), round(yaw, 3)]); used.append((x, z, r))
for r in F["roads"]:                                       # lampadaires le long des rues de la station
    p = np.array([q[:2] for q in (r["pts"] if isinstance(r, dict) else r)], float); acc = 12.0
    for a, b in zip(p, p[1:]):
        L = np.hypot(*(b - a)); d = (b - a) / max(L, .01)
        while acc < L:
            for s in (1, -1):
                q = a + d * acc + np.array([-d[1], d[0]]) * s * 4.2
                if max(abs(q)) < 1960 and at(db, *q) < 45 and free(*q, 22, .35, 7): put("lampes", *q, math.atan2(d[1] * s, -d[0] * s) , 1.5); break
            acc += 30.0
        acc -= L
B = [b["pts"] for b in F["buildings"]]
for b in B:                                                # et devant les grands immeubles
    q = np.array(b, float); c = q.mean(0)
    if max(abs(c)) > 1950: continue
    for a, e in zip(q, q[1:]):
        L = np.hypot(*(e - a))
        if L < 14: continue
        d = (e - a) / L; nn = np.array([-d[1], d[0]]); nn = nn if ((a + e) / 2 + nn * 2 - c) @ nn > 0 else -nn
        for u in np.arange(L / 2 - 26 * int(L / 52), L, 26):
            s = a + d * u + nn * 4.5
            if free(*s, 22, .35, 8): put("lampes", *s, math.atan2(nn[0], nn[1]), 1.5)
lifts = [q[:2] for l in F["lifts"] for q in (l["pts"][0], l["pts"][-1]) if max(abs(q[0]), abs(q[1])) < 1950]
for gx_, gz_ in lifts:
    for k, num, r0, r1, sp in (("rateliers", 3, 11, 34, 4.5), ("gens", 7, 9, 34, 2.4), ("bonshommes", 1, 12, 45, 5)):
        got = 0
        for _ in range(500):
            a = rng.uniform(0, 6.283); r = rng.uniform(r0, r1); x, z = gx_ + r * math.cos(a), gz_ + r * math.sin(a)
            if k == "bonshommes" and at(db, gx_, gz_) > 120: break
            if free(x, z, sp, .20, 8.0): put(k, x, z, rng.uniform(0, 6.283) if k != "rateliers" else math.atan2(gx_ - x, gz_ - z), sp); got += 1
            if got >= num: break
bs = sorted((b for b in B if max(abs(np.mean(b, 0))) < 1900), key=lambda b: min(math.hypot(np.mean(b, 0)[0] - x, np.mean(b, 0)[1] - z) for x, z in lifts))[:34]
for b in bs:                                               # terrasses au pied des bâtiments proches des remontées
    c = np.mean(b, 0); q = np.array(b, float); got = 0
    for _ in range(300):
        i = rng.integers(len(q) - 1); s = q[i] + (q[i + 1] - q[i]) * rng.random(); w = s - c; s = s + w / max(1, np.hypot(*w)) * rng.uniform(3.2, 8)
        if free(*s, 4.2, .16, 8): put("tables", *s, rng.uniform(0, 6.28), 4.2); got += 1
        if got >= 4: break
    for x, z, _ in out["tables"][-got:] if got else []:
        a = rng.uniform(0, 6.28); s = (x + 1.9 * math.cos(a), z + 1.9 * math.sin(a))
        if rng.random() < .55 and at(db, *s) > 1: out["gens"].append([round(s[0], 2), round(s[1], 2), round(math.atan2(x - s[0], z - s[1]), 3)])
json.dump(out, open(D + "/village.json", "w"), separators=(",", ":")); print({k: len(v) for k, v in out.items()})
