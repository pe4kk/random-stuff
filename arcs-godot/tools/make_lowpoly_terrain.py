"""Taille le relief réel en facettes nettes (triangulation irrégulière), en gardant les pistes, routes et bâtiments lisses.
Lancer steepen.py data/ avant (relief réel dont les pentes raides sont accentuées).
Usage : python make_lowpoly_terrain.py data/  -> core_low.f32, mid_low.f32, far_low.f32, core_tint.png, mid_tint.png (une teinte par facette)
Le jeu ET la physique lisent ces mêmes fichiers : ce qu'on voit est ce qu'on skie."""
import numpy as np, sys, os, json
from scipy.spatial import Delaunay
from scipy.ndimage import distance_transform_edt, gaussian_filter, maximum_filter, minimum_filter, map_coordinates
from PIL import Image, ImageDraw
d = sys.argv[-1]; rng = np.random.default_rng(11)
CLIFF = []
ZONE = json.load(open(os.path.join(d, "zone.json"))) if os.path.exists(os.path.join(d, "zone.json")) else {}      # réglages propres à une zone (tools/zones.py)
def facets(h, cell, coarse, fine, k_ridge, jag, rough=0.0, keep_tris=False):
    """points : semis irrégulier + points de crête/creux (forte courbure) ; jag = relief ajouté aux parois raides (m)"""
    n = h.shape[0]; gz, gx = np.gradient(h, cell); slope = 1 - 1 / np.sqrt(1 + gx ** 2 + gz ** 2)
    def semis(step):
        g = np.arange(0, n, step); X, Z = np.meshgrid(g, g)
        return (X + rng.uniform(-.42, .42, X.shape) * step).ravel(), (Z + rng.uniform(-.42, .42, Z.shape) * step).ravel()
    x, z = semis(coarse); xf, zf = semis(fine)
    st = map_coordinates(maximum_filter(slope, 5), [zf.clip(0, n - 1), xf.clip(0, n - 1)], order=1); keep = st > 0.27
    # crêtes et ravins : extrema locaux de l'écart au relief lissé
    dv = h - gaussian_filter(h, coarse * 0.45); w = int(coarse * 0.7) | 1
    ex = ((dv == maximum_filter(dv, w)) & (dv > k_ridge)) | ((dv == minimum_filter(dv, w)) & (dv < -k_ridge)); rz, rx = np.nonzero(ex)
    x = np.concatenate([x, xf[keep], rx, [0, 0, n - 1, n - 1]]).clip(0, n - 1); z = np.concatenate([z, zf[keep], rz, [0, n - 1, 0, n - 1]]).clip(0, n - 1)
    y = map_coordinates(h, [z, x], order=1); s = map_coordinates(slope, [z, x], order=1)
    y = y + rng.uniform(-1, 1, len(y)) * jag * np.clip((s - 0.25) / 0.15, 0, 1) + rng.uniform(-1, 1, len(y)) * rough
    T = Delaunay(np.stack([x, z], 1)); out = np.empty_like(h); tint = np.empty((n, n), np.uint8); col = rng.integers(0, 256, len(T.simplices)).astype(np.uint8)
    for j0 in range(0, n, 256):
        Z, X = np.mgrid[j0:min(n, j0 + 256), 0:n]; P = np.stack([X.ravel(), Z.ravel()], 1).astype(float); t = T.find_simplex(P)
        tr = T.transform[t]; b = np.einsum('nij,nj->ni', tr[:, :2], P - tr[:, 2]); v = y[T.simplices[t]]
        r = (b[:, 0] * v[:, 0] + b[:, 1] * v[:, 1] + (1 - b.sum(1)) * v[:, 2]).reshape(X.shape); out[j0:j0 + 256] = np.where(t.reshape(X.shape) < 0, h[j0:j0 + 256], r); tint[j0:j0 + 256] = col[t].reshape(X.shape)
    if keep_tris: CLIFF.extend([x[T.simplices], z[T.simplices]])
    print(len(T.simplices), "facettes, écart moyen %.2f m, max %.1f m" % (np.abs(out - h).mean(), np.abs(out - h).max())); return out, tint
load = lambda f, n: np.fromfile(os.path.join(d, f), np.float32).reshape(n, n).astype(np.float64)
h = load("core_steep.f32", 2048); m = np.asarray(Image.open(os.path.join(d, "core_mask.png")).convert("RGBA")).astype(float) / 255
feat = json.load(open(os.path.join(d, "features.json"))); N = 2048
# --- terrassement : une piste est une plateforme presque plate en travers, taillée dans la pente, avec un talus net de chaque côté
LIM = {"novice": 3.0, "easy": 3.5, "intermediate": 6.0, "advanced": 10.0, "expert": 14.0, "freeride": 90.0}      # dévers maximal (degrés)
ROAD = ("Route", "Accès", "Ski tranquille", "Courbaton", "Tommelet", "Chemin")      # chemins : étroits et plats, pas des boulevards
road = lambda p: str(p["name"] or "").startswith(ROAD)
def bench(h):
    from scipy.spatial import cKDTree
    from scipy.ndimage import gaussian_filter1d as gf
    H = lambda P: map_coordinates(h, [(P[:, 1] + 2048) / 2 - .5, (P[:, 0] + 2048) / 2 - .5], order=1, mode="nearest")
    NAR = np.zeros((N, N)); W = np.zeros((N, N)); T = np.zeros((N, N)); B = np.zeros((N, N)); HW = np.zeros((N, N))
    for p in feat["pistes"]:
        if p["area"] or len(p["pts"]) < 2 or p["diff"] == "freeride": continue
        q = np.array(p["pts"], float); L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
        if L[-1] < 6: continue
        s = np.linspace(0, L[-1], max(4, int(L[-1] / 2))); ds = s[1] - s[0]; sm = lambda a, m_: gf(a, m_ / ds, mode="nearest")
        c = np.stack([sm(np.interp(s, L, q[:, k]), 5) for k in (0, 1)], 1); t = np.stack([sm(np.gradient(c[:, k]), 8) for k in (0, 1)], 1); t /= np.maximum(np.linalg.norm(t, axis=1), 1e-9)[:, None]; n = np.stack([-t[:, 1], t[:, 0]], 1)
        A = sm(H(c), 7); tn = sm((H(c + n * 13) - H(c - n * 13)) / 26, 10); lim = np.tan(np.radians(2.5 if road(p) else LIM.get(p["diff"], 6.0))); tp = lim * np.tanh(tn / lim); g = np.gradient(A, ds)
        a = np.degrees(np.arctan(np.abs(tn))); hw = np.full(len(a), 6.5) if road(p) else sm(20.0 - 5.0 * np.clip((a - 10) / 12, 0, 1), 12)
        D = {sd: sm(H(c + n * (sd * hw)[:, None]) - (A + tp * sd * hw), 8) for sd in (-1, 1)}
        wb = {sd: sm(np.clip(np.abs(D[sd]) / np.maximum(0.93 - np.abs(tn), 0.2), 4.0, 36.0), 8) for sd in (-1, 1)}      # talus à 43° au plus
        i0, j0 = np.floor((c.min(0) - 60 + 2048) / 2).astype(int).clip(0, N - 1); i1, j1 = np.ceil((c.max(0) + 60 + 2048) / 2).astype(int).clip(1, N)
        if i1 <= i0 or j1 <= j0: continue
        J, I = np.mgrid[j0:j1, i0:i1]; P = np.stack([(I.ravel() + .5) * 2 - 2048, (J.ravel() + .5) * 2 - 2048], 1); dist, k = cKDTree(c).query(P, distance_upper_bound=58.0); ok = np.isfinite(dist); P, dist, k, J, I = P[ok], dist[ok], k[ok], J.ravel()[ok], I.ravel()[ok]
        v = ((P - c[k]) * n[k]).sum(1); u = ((P - c[k]) * t[k]).sum(1); u = np.where((k == 0) | (k == len(c) - 1), u, 0); dn = np.where(v > 0, 1, -1)
        w_ = np.where(dn > 0, wb[1][k], wb[-1][k]); b = np.clip(1 - (dist - hw[k]) / w_, 0, 1)
        tt = A[k] + tp[k] * v + g[k] * u; ww = (b ** 2 + 1e-9) / (dist ** 2 + 9) * np.where(road(p) & (dist < 9), 8.0, 1.0)      # un chemin garde sa propre plateforme quand une autre piste passe à côté
        T[J, I] += tt * ww; W[J, I] += ww; NAR[J, I] += ww * road(p); HW[J, I] += hw[k] * ww; B[J, I] = np.maximum(B[J, I], b)
    B *= np.clip(distance_transform_edt(m[..., 3] < .3) * 2.0 / 8 - .25, 0, 1); z = W > 0
    # l'écart au relief naturel est lissé (~8 m) : le relief fin de la piste reste doux, seule la limite avec le hors-piste est franche
    dl = np.zeros((N, N)); dl[z] = T[z] / W[z] - h[z]; q_ = z * 1.0; lis = lambda sg: gaussian_filter(dl * q_, sg) / np.maximum(gaussian_filter(q_, sg), 1e-9); nr = gaussian_filter(np.where(z, NAR / np.maximum(W, 1e-12), 0), 2); dl = lis(4) * (1 - nr) + lis(1.2) * nr; o = h + dl * B * z; hw = np.full((N, N), 20.0); hw[z] = HW[z] / W[z]
    print("terrassement : %.1f ha, déblai/remblai moyen %.2f m, max %.1f m" % ((np.abs(o - h) > .2).sum() * 4e-4, np.abs(o - h)[B > .5].mean(), np.abs(o - h).max())); return o, hw
h, HWM = bench(h)
# --- piste damée : ruban de ~40 m autour de l'axe (les surfaces OSM faisaient des boulevards de 100 m), bord un peu irrégulier
im = Image.new("L", (N, N), 0); dr = ImageDraw.Draw(im)
for p in feat["pistes"]:
    if not p["area"]: dr.line([((x + 2048) / 2, (z + 2048) / 2) for x, z in p["pts"]], fill=255, width=1)
axis = distance_transform_edt(np.asarray(im) < 128) * 2.0
wob = gaussian_filter(rng.standard_normal((N, N)), 9); wob = wob / wob.std() * 1.6
keep = np.clip((HWM + wob - axis) / 4.0 + 0.5, 0, 1); keep[(m[..., 1] < 0.05) & (m[..., 3] > 0.05)] = 1
R = np.minimum(m[..., 0], keep)
# l'axe de chaque piste est toujours damé (5 m de chaque côté), et sans sapin
R = np.maximum(R, np.clip((np.minimum(HWM, 8.0) - 1.5 - axis) / 3.0 + 0.5, 0, 1) * (m[..., 3] < .3))
tr = np.fromfile(os.path.join(d, "trees.f32"), np.float32).reshape(-1, 3); ij = ((tr[:, :2] + 2048) / 2).astype(int).clip(0, N - 1); away = (axis[ij[:, 1], ij[:, 0]] > 7.5) | (np.abs(tr[:, :2]) > 2046).any(1)
tr[away].tofile(os.path.join(d, "trees.f32")); print("sapins retirés de l'axe des pistes :", (~away).sum())
out = np.asarray(Image.open(os.path.join(d, "core_mask.png")).convert("RGBA")).copy(); out[..., 0] = (R * 255).astype(np.uint8); Image.fromarray(out).save(os.path.join(d, "core_mask_low.png"))
# --- tremplins sur le côté de la piste : élan de 13 m, lèvre franche
def height(x, z): return map_coordinates(h, [[(z + 2048) / 2 - .5], [(x + 2048) / 2 - .5]], order=1)[0]
kick = []; GX, GZ = np.meshgrid((np.arange(N) + .5) * 2 - 2048, (np.arange(N) + .5) * 2 - 2048); add = np.zeros((N, N))
for name, step, off in ZONE.get("kick") or (("Belvédère", 170, 9.0), ("Cachette", 190, 14.5), ("Mont-Blanc", 170, 9.0), ("Arpette", 200, 9.0), ("Clair Blanc", 200, 9.0), ("Vallée de l'Arc 1", 220, 9.0)):
    side = 1; count = 0
    for p in feat["pistes"]:
        if p["area"] or p["name"] != name: continue
        q = np.array(p["pts"], float); q = q[(np.abs(q) < 1950).all(1)]
        if len(q) < 2: continue
        if height(*q[0]) < height(*q[-1]): q = q[::-1]
        L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); s0 = 70.0
        while s0 < L[-1] - 60:
            a = np.array([np.interp(s0, L, q[:, k]) for k in (0, 1)]); b = np.array([np.interp(s0 + 14, L, q[:, k]) for k in (0, 1)]); t = (b - a) / max(1e-6, np.linalg.norm(b - a)); w = np.array([-t[1], t[0]])
            c = a + w * (2.5 if count % 3 == 1 and name != "Cachette" else off) * side; drop = (height(*(c - t * 10)) - height(*(c + t * 16))) / 26
            ok = 0.10 < drop < 0.45 and all((axis if False else R)[int((z + 2048) / 2), int((x + 2048) / 2)] > .8 for x, z in (c - t * 14, c, c + t * 10)) and all(np.hypot(c[0] - k["x"], c[1] - k["z"]) > 60 for k in kick)
            if ok:
                big = 1.0 + 0.5 * rng.random(); u = (GX - c[0]) * t[0] + (GZ - c[1]) * t[1]; v = (GX - c[0]) * w[0] + (GZ - c[1]) * w[1]
                prof = np.where(u < 0, np.clip((u + 13) / 13, 0, 1) ** 1.6, np.clip(1 - u / 3.0, 0, 1)); add = np.maximum(add, 1.25 * big * prof * np.clip((4.6 - np.abs(v)) / 2.0, 0, 1))
                kick.append({"x": round(float(c[0]), 2), "z": round(float(c[1]), 2), "yaw": round(float(np.arctan2(t[0], t[1])), 4), "h": round(1.25 * big, 2)}); side = -side; count += 1; s0 += step * rng.uniform(.75, 1.25)
            else: s0 += 12
# --- ondulations : trois vagues d'un demi-mètre en travers de la piste, entre les tremplins
waves = []
for name in ZONE.get("waves") or ("Belvédère", "Cachette", "Mont-Blanc"):
    for p in feat["pistes"]:
        if p["area"] or p["name"] != name: continue
        q = np.array(p["pts"], float); q = q[(np.abs(q) < 1950).all(1)]
        if len(q) < 2: continue
        if height(*q[0]) < height(*q[-1]): q = q[::-1]
        L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); s0 = 190.0
        while s0 < L[-1] - 110:
            at = lambda s: np.array([np.interp(s, L, q[:, k]) for k in (0, 1)])
            a, mid_, b = at(s0), at(s0 + 28), at(s0 + 56); t = (b - a) / max(1e-6, np.linalg.norm(b - a)); w = np.array([-t[1], t[0]]); drop = (height(*a) - height(*b)) / 56
            if 0.10 < drop < 0.35 and abs(np.dot(mid_ - a, w)) < 3 and all(np.hypot(mid_[0] - k["x"], mid_[1] - k["z"]) > 50 for k in kick) and all(np.hypot(*(mid_ - o)) > 150 for o in waves):
                u = (GX - a[0]) * t[0] + (GZ - a[1]) * t[1]; v = (GX - a[0]) * w[0] + (GZ - a[1]) * w[1]
                add = np.maximum(add, 0.24 * (1 - np.cos(u / 18.6667 * 2 * np.pi)) * ((u > 0) & (u < 56)) * np.clip((15 - np.abs(v)) / 4, 0, 1)); waves.append(mid_); s0 += 330
            else: s0 += 15
print(len(waves), "séries d'ondulations")
json.dump(kick, open(os.path.join(d, "kickers.json"), "w")); print(len(kick), "tremplins")
# corniches : ruptures nettes de 1 à 2 m qui courent en travers des pentes, par endroits
gz, gx = np.gradient(gaussian_filter(h, 3), 2.0); sl = np.hypot(gx, gz); no = lambda s: (lambda a: a / a.std())(gaussian_filter(rng.standard_normal((N, N)), s))
ph = ((h + no(22) * 4.5) / 19.0) % 1.0; patch = np.clip(no(28) - 0.25, 0, 1) * np.clip((sl - 0.18) / 0.1, 0, 1) * np.clip((0.75 - sl) / 0.15, 0, 1)
ledge = 1.9 * np.where(ph > 0.10, (1 - ph) / 0.90, ph / 0.10) * patch
c, tint = facets(h, 2.0, 5.0, 3.6, 0.6, 2.6, 0.30, True); c = c + ledge
soft = np.maximum(R, (m[..., 3] > .3) * 1.0)                      # pistes et bâtiments : relief d'origine, raccord court : la neige non damée est plus haute que la piste
w = np.clip(gaussian_filter(maximum_filter(soft, 3), 1.0) * 1.35, 0, 1); w = w * w * (3 - 2 * w); far_ = distance_transform_edt(soft < .5) * 2.0; lip = 0.75 * (1 - w) * np.clip((38 - far_) / 26, 0, 1)
low = c * (1 - w) + h * w + add + lip; low.astype(np.float32).tofile(os.path.join(d, "core_low.f32")); Image.fromarray(tint).save(os.path.join(d, "core_tint.png"))
# parois : les triangles raides sont exportés tels quels (arêtes nettes), par blocs de 256 m
tx, tz = CLIFF; ty = map_coordinates(low, [tz, tx], order=1); V = np.stack([(tx + .5) * 2 - 2048, ty, (tz + .5) * 2 - 2048], -1)
nr = np.cross(V[:, 2] - V[:, 0], V[:, 1] - V[:, 0]); L = np.linalg.norm(nr, axis=1); nr /= np.maximum(L, 1e-6)[:, None]; nr *= np.sign(nr[:, 1])[:, None]
cx, cz = tx.mean(1).astype(int).clip(0, N - 1), tz.mean(1).astype(int).clip(0, N - 1)
ok = (1 - nr[:, 1] > 0.355) & (L > 1.0) & (maximum_filter(R, 5)[cz, cx] < .05) & (m[cz, cx, 3] < .3); ok &= (np.abs(V[..., [0, 2]]).max((1, 2)) < 2010)      # au bord, la triangulation donne des lames de 300 m
V, nr = V[ok], nr[ok]; _, iv = np.unique(np.round(V.reshape(-1, 3) / .05).astype(int), axis=0, return_inverse=True); iv = iv.ravel(); av = np.zeros((iv.max() + 1, 3)); np.add.at(av, iv, np.repeat(nr, 3, 0))
V = V + (av / np.maximum(np.linalg.norm(av, axis=1), 1e-6)[:, None])[iv].reshape(-1, 3, 3) * 0.22      # décalées ensemble aux sommets communs : pas de jour entre deux faces
fl = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])[:, 1] > 0; V[fl] = V[fl][:, [0, 2, 1]]        # face avant de Godot : sens horaire
key = np.floor((V[:, 0, 0] + 2048) / 256).astype(int) + 16 * np.floor((V[:, 0, 2] + 2048) / 256).astype(int); od = np.argsort(key, kind="stable"); ks, st = np.unique(key[od], return_index=True); st = list(st) + [len(od)]
with open(os.path.join(d, "cliffs.bin"), "wb") as f:
    f.write(np.array([len(ks)], "<i4").tobytes())
    for i, k in enumerate(ks):
        o = od[st[i]:st[i + 1]]; c0 = np.array([(k % 16) * 256 - 1920, 0, (k // 16) * 256 - 1920], float); c0[1] = V[o][..., 1].mean()
        f.write(np.array([len(o) * 3], "<i4").tobytes()); f.write(c0.astype("<f4").tobytes()); f.write((V[o] - c0).astype("<f4").reshape(-1, 3).tobytes()); f.write(np.repeat(nr[o], 3, 0).astype("<f4").tobytes())
print(ok.sum(), "faces de falaise")
if ZONE: sys.exit()      # le relief lointain est commun à toutes les zones
h = load("mid_h.f32", 1024); c, tint = facets(h, 16.0, 7.0, 4.0, 5.0, 9.0); c.astype(np.float32).tofile(os.path.join(d, "mid_low.f32")); Image.fromarray(tint).save(os.path.join(d, "mid_tint.png"))
h = load("far_h.f32", 2048); c, tint = facets(h, 40.0, 8.0, 5.0, 12.0, 14.0); c.astype(np.float32).tofile(os.path.join(d, "far_low.f32"))
