#!/usr/bin/env python3
"""Assemble les zones (carrés de 4 096 m, 100 m de recouvrement) en un seul terrain de 8 192 m : x et z de -2048 à 6144.
Usage : stitch.py zones data      (zones/A = Arc 1600, B = Villaroger, C = Aiguille Rouge, D = Arc 1800 haut et col de la Chal)
Relief fondu sur 40 m au milieu du recouvrement ; chaque objet appartient à une seule zone (limite à 1 970 m)."""
import json, os, struct, sys, io, numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates
Z, D = sys.argv[1], sys.argv[2]; OFF = {"A": (0, 0), "B": (3996, 0), "C": (3996, 3996), "D": (0, 3996)}; LO, N, CUT, END = -2048, 4096, 1970.0, 6036.0
P = lambda z, f: os.path.join(Z, z, f); ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def owner(x, z): return np.where(z < CUT, np.where(x < CUT, "A", "B"), np.where(x < CUT, "D", "C"))
def inside(x, z): return (np.maximum(x, z) < END)
def paste(big, get, cell):
    """colle les quatre zones, chacune sur son domaine"""
    n = big.shape[0]; c = LO + (np.arange(n) + .5) * cell; k = int(round(4096 / cell)); X = {"A": c < CUT, "B": c >= CUT}
    for z, (ox, oz) in OFF.items():
        a = get(z); i0 = int(round((ox - 2048 - LO) / cell)); j0 = int(round((oz - 2048 - LO) / cell)); lx = c < CUT if ox == 0 else c >= CUT; lz = c < CUT if oz == 0 else c >= CUT
        ii = np.flatnonzero(lx & (np.arange(n) >= i0) & (np.arange(n) < i0 + k)); jj = np.flatnonzero(lz & (np.arange(n) >= j0) & (np.arange(n) < j0 + k))
        big[jj[0]:jj[-1] + 1, ii[0]:ii[-1] + 1] = a[jj[0] - j0:jj[-1] + 1 - j0, ii[0] - i0:ii[-1] + 1 - i0]
    e = int(round((6044 - LO) / cell)); big[:, e:] = big[:, e - 1:e]; big[e:] = big[e - 1:e]; return big
# ---- relief : fondu dans le recouvrement, relief moyen au-delà du dernier relevé
c = LO + (np.arange(N) + .5) * 2; w = ss(1950, 1990, c).astype("f4"); H = np.zeros((N, N), "f4"); LOW = {z: np.fromfile(P(z, "core_low.f32"), "<f4").reshape(2048, 2048) for z in OFF}
for z, (ox, oz) in OFF.items():
    i0, j0 = (ox - 2048 - LO) // 2, (oz - 2048 - LO) // 2; wx = (w if ox else 1 - w)[i0:i0 + 2048]; wz = (w if oz else 1 - w)[j0:j0 + 2048]; H[j0:j0 + 2048, i0:i0 + 2048] += LOW[z] * wx * wz[:, None]
mid = np.fromfile(D + "/mid_low.f32", "<f4").reshape(1024, 1024); m = ss(5984, 6036, np.maximum(c[None], c[:, None])).astype("f4"); f = (c + 8192) / 16 - .5; far = map_coordinates(mid, np.meshgrid(f, f, indexing="ij"), order=1, output="f4")
H = np.where(m > 0, H * (1 - m) + far * m, H); q = np.maximum(c[None], c[:, None]) > 1950; H[q] = np.round(H[q] * 1024) / 1024
def hat(A, ox, oz, x, z): return map_coordinates(A, [(z - oz) / 2 - .5, (x - ox) / 2 - .5], order=1, mode="nearest")
# ---- images et grilles
img = lambda f, mode: lambda z: np.asarray(Image.open(P(z, f)).convert(mode))
M = paste(np.zeros((N, N, 4), "u1"), img("core_mask_low.png", "RGBA"), 2); e = int((6030 - LO) / 2); M[:, e:, :1] = 0; M[e:, :, :1] = 0; M[:, e:, 3] = 0; M[e:, :, 3] = 0; Image.fromarray(M).save(D + "/core_mask_low.png")
Image.fromarray(paste(np.zeros((N, N), "u1"), img("core_tint.png", "L"), 2)).save(D + "/core_tint.png")
paste(np.zeros((2048, 2048, 2), "f4"), lambda z: np.fromfile(P(z, "groom.f32"), "<f4").reshape(1024, 1024, 2), 4).astype("<f2").tofile(D + "/groom.f16")
B = paste(np.zeros((8192, 8192, 2), "u1"), img("moguls.bin", "LA"), 1); tiles = []; at = []      # bosses : seules les pages de 128 m qui en contiennent sont gardées
for tz in range(64):
    for tx in range(64):
        a = B[tz * 128:tz * 128 + 129, tx * 128:tx * 128 + 129]
        if a[..., 1].any() or a[..., 0].any(): t = np.zeros((130, 130, 2), "u1"); t[:a.shape[0], :a.shape[1]] = a; tiles.append(t); at.append((tx, tz))
rows = -(-len(tiles) // 16); A = np.zeros((rows * 130, 2080, 2), "u1")
for i, t in enumerate(tiles): A[i // 16 * 130:i // 16 * 130 + 130, i % 16 * 130:i % 16 * 130 + 130] = t
b = io.BytesIO(); Image.fromarray(A, "LA").save(b, "PNG", optimize=True); open(D + "/moguls.bin", "wb").write(struct.pack("<I", len(at)) + b"".join(struct.pack("<HH", *q) for q in at) + b.getvalue())
# ---- objets : les places laissées par Arc 1600 sont reprises par d'autres, pour que chaque sapin et chaque rocher garde son numéro
for f, k in (("forest.f32", 3), ("groves.f32", 3), ("rocks.f32", 6)):
    base = np.fromfile(P("A", f), "<f4").reshape(-1, k); add = []
    for z, (ox, oz) in OFF.items():
        if z == "A": continue
        t = np.fromfile(P(z, f), "<f4").reshape(-1, k).astype(float); t[:, 0] += ox; t[:, 1] += oz; add.append(t[(owner(t[:, 0], t[:, 1]) == z) & inside(t[:, 0], t[:, 1])])
    add = np.vstack(add).astype("f4"); gone = np.flatnonzero(owner(base[:, 0], base[:, 1]) != "A"); g = min(len(gone), len(add)); base[gone[:g]] = add[:g]; out = np.vstack([np.delete(base, gone[g:], 0), add[g:]]); out.astype("<f4").tofile(D + "/" + f); print(f, len(out))
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
def lone(v, nr):
    """petits pans isolés à peine assez raides (moins de 5 faces d'un seul tenant) : posés en damier sur la neige, ils ne faisaient pas une paroi"""
    n = len(v) // 3; _, iv = np.unique(np.round(v / .06).astype(int), axis=0, return_inverse=True); iv = iv.ravel(); f = np.repeat(np.arange(n), 3); k = iv.max() + 1
    _, lab = connected_components(coo_matrix((np.ones(3 * n), (f, iv + n)), shape=(n + k, n + k)), directed=False); lab = lab[:n]; size = np.bincount(lab); steep = np.zeros(size.size); np.maximum.at(steep, lab, 1 - nr[::3, 1])
    return np.repeat((size[lab] < 5) & (steep[lab] < .52) | (size[lab] < 9) & (steep[lab] < .42), 3)
blocks = []; nt = 0; gone = 0
for z, (ox, oz) in OFF.items():
    r = open(P(z, "cliffs.bin"), "rb"); parts = []
    for b_ in range(struct.unpack("<I", r.read(4))[0]):
        n = struct.unpack("<I", r.read(4))[0]; o = np.array(struct.unpack("<3f", r.read(12))); v = np.frombuffer(r.read(n * 12), "<f4").reshape(-1, 3).astype(float) + o; parts.append((o, v, np.frombuffer(r.read(n * 12), "<f4").reshape(-1, 3)))
    bad = lone(np.vstack([q[1] for q in parts]), np.vstack([q[2] for q in parts])); gone += bad.sum() // 3; at_ = 0
    for o, v, nr in parts:
        X, Y = v[:, 0] + ox, v[:, 2] + oz; T = v.reshape(-1, 3, 3).mean(1); k = np.repeat((owner(T[:, 0] + ox, T[:, 2] + oz) == z) & inside(T[:, 0] + ox, T[:, 2] + oz), 3) & ~bad[at_:at_ + len(v)]; at_ += len(v)
        if not k.any(): continue
        X, Y, y, nr = X[k], Y[k], v[k, 1], nr[k]
        if z != "A" or X.max() > 1940 or Y.max() > 1940: y = y + hat(H, LO, LO, X, Y) - hat(LOW[z], ox - 2048, oz - 2048, X, Y)
        p = o + [ox, 0, oz]; blocks.append(struct.pack("<I3f", len(X), *p) + (np.stack([X, y, Y], 1) - p).astype("<f4").tobytes() + nr.astype("<f4").tobytes()); nt += len(X) // 3
print("pans isolés retirés", gone)
for k in range(4): j, i = (k // 2) * 2048, (k % 2) * 2048; H[j:j + 2048, i:i + 2048].astype("<f4").tofile(D + "/core_low_%d.f32" % k)
open(D + "/cliffs.bin", "wb").write(struct.pack("<I", len(blocks)) + b"".join(blocks)); print("falaises", nt, "faces,", len(blocks), "blocs")
J = lambda z, f: json.load(open(P(z, f))); dump = lambda v, f: json.dump(v, open(D + "/" + f, "w"), separators=(",", ":"), ensure_ascii=False)
def mine(z, x, y): return bool(owner(x, y) == z) and max(x, y) < 5990
for f in ("kickers.json", "sauts.json"):
    out = []
    for z, (ox, oz) in OFF.items():
        for k in J(z, f):
            k["x"] = round(k["x"] + ox, 2); k["z"] = round(k["z"] + oz, 2)
            if mine(z, k["x"], k["z"]) and not (z != "A" and min(abs(k["x"] - CUT), abs(k["z"] - CUT)) < 45): out.append(k)
    dump(out, f); print(f, len(out))
out = []
for z, (ox, oz) in OFF.items():
    for g in J(z, "couloirs.json"):
        g["pts"] = [[round(x + ox, 1), round(y + oz, 1)] for x, y in g["pts"]]
        if all(mine(z, *q) for q in g["pts"]): out.append(g)
dump(out, "couloirs.json"); print("couloirs", len(out))
V = {}
for z, (ox, oz) in OFF.items():
    if os.path.exists(P(z, "village.json")):
        for k, l in J(z, "village.json").items(): V.setdefault(k, []).extend([round(x + ox, 2), round(y + oz, 2), a] for x, y, a in l if mine(z, x + ox, y + oz))
dump(V, "village.json"); print("village", {k: len(v) for k, v in V.items()})
# ---- tracés : une piste ou une remontée présente dans plusieurs zones n'est gardée qu'une fois
F = J("A", "features.json"); ids = {p["id"] for k in ("pistes", "lifts") for p in F[k]}; ends = lambda r: tuple(round(v) for q in (r["pts"][0], r["pts"][-1]) for v in q)
near = lambda s, e: any((e[0] + a, e[1] + b_, e[2] + c_, e[3] + d_) in s for a in (-1, 0, 1) for b_ in (-1, 0, 1) for c_ in (-1, 0, 1) for d_ in (-1, 0, 1)); seen = {k: {ends(r) for r in F[k]} for k in ("roads", "buildings")}; pl = {(p["name"]) for k in ("places", "pois") for p in F[k] if p["name"]}
for z, (ox, oz) in OFF.items():
    if z == "A": continue
    G = J(z, "features.json"); mv = lambda pts: [[round(x + ox, 2), round(y + oz, 2)] for x, y in pts]
    for k in ("pistes", "lifts", "roads", "buildings"):
        for r in G[k]:
            r["pts"] = mv(r["pts"])
            if "id" in r:
                if r["id"] in ids: continue
                ids.add(r["id"])
            else:
                if k == "buildings" and all(max(abs(x), abs(y)) < 2048 for x, y in r["pts"]): continue
                if near(seen[k], ends(r)): continue
                seen[k].add(ends(r))
            F[k].append(r)
    for k in ("places", "pois"):
        for r in G[k]:
            if r["name"] in pl: continue
            pl.add(r["name"]); r["p"] = mv([r["p"]])[0]; F[k].append(r)
NOM = {"Dou de l'homme": "Dou de l'Homme", "Kilometre Lance": "Kilomètre Lancé", "KL": "Kilomètre Lancé"}      # orthographes d'OpenStreetMap
for p in F["pistes"]: p["name"] = NOM.get(p["name"], p["name"])
F["lifts"] = [l for l in F["lifts"] if l["name"]]
F["farBuildings"] = [b for b in F["farBuildings"] if not all(LO < x < 6144 and LO < y < 6144 for x, y in b["pts"])]; F["meta"] = {"cx": 996300, "cy": 6506100, "coreHalf": 4096, "centre": [2048, 2048]}
dump(F, "features.json"); print({k: len(v) for k, v in F.items()}, "pages de bosses", len(at))
