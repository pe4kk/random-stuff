#!/usr/bin/env python3
"""Snowpark des Arcs (Apocalypse Park, téléski Snow Park) : couloir remodelé, tables, kickers, rails et box.
Usage : make_parc.py data [--plan]      (une seule fois sur un terrain sans parc, après make_itineraires.py ; --plan : calcule et affiche sans rien écrire)
- axe et place tirés du vrai snowpark (OpenStreetMap 367871544) ; s = distance le long de l'axe, v = écart à gauche(-) / droite(+) en descendant ;
- le terrain (maille de 2 m) reçoit seulement la pente de fond ; chaque module est une forme exacte, écrite dans data/parc.json et lue par scripts/parc.gd
  pour l'image ET pour la physique : profil en long (u, y) depuis la lèvre, demi-largeurs, flancs ;
- chaque table est dimensionnée par un calcul de vol avec les réglages de scripts/skier.gd."""
import json, math, struct, sys, numpy as np
from scipy.ndimage import map_coordinates
from scipy.interpolate import PchipInterpolator
from scipy.spatial import cKDTree
from PIL import Image
D = sys.argv[1]; PLAN = "--plan" in sys.argv; LO = -2048; HALF, EDGE = 41.0, 17.0
AXE = [(466, 1648), (412, 1530), (300, 1385), (-40, 1335), (-112, 1346)]
PROFIL = [(0, 2207.2), (45, 2202.6), (85, 2199.8), (115, 2195.4), (330, 2157.6), (360, 2154.6), (500, 2141.6), (530, 2135.6), (640, 2105.4), (697, 2087.6), (726, 2083.6)]
def rounded(P, R):
    P = np.array(P, float); out = [P[0]]
    for a, b, c in zip(P, P[1:], P[2:]):
        u, w = (a - b) / np.hypot(*(a - b)), (c - b) / np.hypot(*(c - b)); t = min(R / math.tan(math.acos(np.clip(u @ w, -1, 1)) / 2), .48 * np.hypot(*(a - b)), .48 * np.hypot(*(c - b)))
        out += [(1 - k) ** 2 * (b + u * t) + 2 * k * (1 - k) * b + k * k * (b + w * t) for k in np.linspace(0, 1, 24)]
    o = np.array(out + [P[-1]]); L = np.r_[0, np.cumsum(np.hypot(*np.diff(o, axis=0).T))]; s = np.arange(0, L[-1], .5); return np.c_[np.interp(s, L, o[:, 0]), np.interp(s, L, o[:, 1])]
C = rounded(AXE, 90); n = len(C); F_ = np.gradient(C, axis=0); F_ /= np.hypot(*F_.T)[:, None]; W_ = np.c_[-F_[:, 1], F_[:, 0]]
B = PchipInterpolator(*zip(*PROFIL)); slope = lambda s: float(-(B(s + .5) - B(s - .5)))
at = lambda s, v: (np.array([np.interp(s * 2, np.arange(n), C[:, k]) + v * np.interp(s * 2, np.arange(n), W_[:, k]) for k in (0, 1)]))
yaw = lambda s: math.atan2(np.interp(s * 2, np.arange(n), F_[:, 0]), np.interp(s * 2, np.arange(n), F_[:, 1]))
G, BOOST, MU = 9.81, 1.45, .022
def roll(v, s0, s1, tuck, cap):      # vitesse le long de la pente de fond (mêmes frottements que le jeu)
    s = s0
    while s < s1:
        q = math.atan(slope(s)); a = G * BOOST * math.sin(q) - MU * G * math.cos(q) - .5 * 1.2 * (.55 - .3 * tuck) / 42 * v * v - .012 * max(0, v - 28) ** 2; v = min(cap, math.sqrt(max(1, v * v + 2 * a * .5))); s += .5 * math.cos(q)
    return v
def table(s, D_, th, R, dk, dl, gam, wk, wl, **k):
    """profil (u depuis la lèvre, y absolu) : élan en arc de cercle, lèvre nette, plat, rupture arrondie, réception raide raccordée à la pente"""
    th, dl, gam = map(math.radians, (th, dl, gam)); be = math.atan(slope(s - 6)); La = R * (math.sin(be) + math.sin(th)) + .9 * math.cos(th); u = np.arange(-La, 0, .3); P = []
    y = float(B(s - La)); a = -be; x = -La; st = .3
    while x < -.9 * math.cos(th) - 1e-6 and a < th: P.append((x, y)); x += st * math.cos(a + st / R / 2); y += st * math.sin(a + st / R / 2); a += st / R
    lip = y + (0 - x) * math.tan(th); P = [(-La - 3, float(B(s - La - 3)) - .12)] + P + [(0., lip), (.12, lip - .10), (.12 + dk * .45, lip - dk)]
    yd = lip - dk; yk = yd - (D_ - .12 - dk * .45) * math.tan(dl); r = 5.0; t = r * math.tan((gam - dl) / 2); x = P[-1][0]
    for q in np.arange(x + 1, D_ - t, 1.0): P.append((q, yd - (q - x) * math.tan(dl)))
    for q in np.linspace(0, 1, 7): a = dl + (gam - dl) * q; P.append((D_ - t * math.cos(dl) + r * (math.sin(a) - math.sin(dl)), yk + t * math.sin(dl) - r * (math.cos(dl) - math.cos(a))))      # rupture
    x, y = P[-1]; end = None
    while x < D_ + 60:
        x += .5; y -= .5 * math.tan(gam); b = float(B(s + x)); e = 1.6; dd = y - b; m = max(y, b) + (max(e - abs(dd), 0) ** 2) / (4 * e)      # raccord doux avec la pente
        if dd < -e: P += [(x, b - .02), (x + 2.5, float(B(s + x + 2.5)) - .15)]; end = x; break
        P.append((x, m))
    return dict(kind="table", s=s, P=P, lip=lip, gap=D_, th=th, len=end, wk=wk, wl=wl, La=La, haut=yk - float(B(s + D_)), **k)
def fly(m, v, pop=0.):
    X = np.array(m["P"]); vx, vy = v * math.cos(m["th"]), v * math.sin(m["th"]) + pop; x, y, t = 0.01, m["lip"] + .01, 0
    while True:
        dt = .005; vy -= G * dt; sp = math.hypot(vx, vy); q = 1 - .5 * 1.2 * .5 / 80 * sp * dt; vx *= q; vy *= q; x += vx * dt; y += vy * dt; t += dt; g = np.interp(x, X[:, 0], X[:, 1]) if x < X[-1, 0] else float(B(m["s"] + x))
        if y < g and x > .5:
            a = math.atan2(-(np.interp(x + .3, X[:, 0], X[:, 1]) - np.interp(x - .3, X[:, 0], X[:, 1])) if x < X[-1, 0] - 1 else slope(m["s"] + x) * .6, .6); return x, t, math.hypot(vx, vy) * math.sin(math.atan2(-vy, vx) - a), math.hypot(vx, vy)
# ---------------------------------------------------------------- les trois lignes : bleue à droite, rouge au milieu, noire à gauche
LINES = {"bleue": dict(v=25., tuck=0., cap=13.0), "rouge": dict(v=1., tuck=.45, cap=17.5), "noire": dict(v=-24., tuck=.8, cap=20.)}
MODS = [
    table(178, 7.0, 12, 13, .35, 3, 22, 3.0, 5.0, ligne="bleue"), table(552, 7.5, 9.5, 14, .35, 7, 27, 3.0, 5.0, ligne="bleue"), table(610, 8.0, 10, 14, .35, 7, 27, 3.0, 5.0, ligne="bleue"),
    table(184, 12., 16, 17, .5, 2, 25, 3.2, 5.8, ligne="rouge"), table(550, 14., 12.5, 20, .5, 6, 31, 3.2, 6.0, ligne="rouge"), table(613, 15., 13, 20, .5, 6, 31, 3.2, 6.2, ligne="rouge"),
    table(190, 17., 19, 20, .7, 3, 28, 3.4, 6.8, ligne="noire"), table(545, 20., 17, 23, .7, 6, 33, 3.4, 7.0, ligne="noire"), table(616, 19., 8.5, 30, .7, 6, 33, 3.6, 7.4, ligne="noire")]
def ramp(s, h, l=3.6):      # petit élan de neige devant un rail
    P = [(-l - 1.5, float(B(s - l - 1.5)) - .1)]; k = slope(s)
    for u in np.linspace(-l, 0, 13): P.append((u, float(B(s + u)) + h * ((u + l) / l) ** 1.7))
    return P + [(.08, P[-1][1] - .12), (.3, float(B(s + .3)) - .1)]
def rail(s, L, h, kind, ligne, form="droit", w=.09, nom=""):
    """dessus du rail (u depuis le bout de l'élan) : 0,5 m de vide, puis L mètres"""
    u = np.linspace(0, 1, 33); base = np.array([float(B(s + .5 + L * q)) for q in u]); y = base[0] + h + (base[-1] + h - base[0] - h) * u
    if form == "arc": y = y + .75 * np.sin(u * math.pi)
    if form == "casse": y = np.interp(u, [0, .3, .7, 1], [base[0] + h + .15, base[0] + h - L * .3 * slope(s) * 2.0, base[0] + h - L * .3 * slope(s) * 2.0 - .10, base[-1] + h * .75])
    return dict(kind=kind, s=s, P=ramp(s, h * .92), rail=[[round(.5 + L * q, 3), round(float(z), 3)] for q, z in zip(u, y)] if form != "droit" else [[.5, round(float(y[0]), 3)], [.5 + L, round(float(y[-1]), 3)]], wk=1.3 if kind == "box" else 1.0, wl=1.3 if kind == "box" else 1.0, w=w, ligne=ligne, len=L, h=h, form=form)
MODS += [rail(376, 12, .38, "box", "bleue", w=.42), rail(424, 14, .42, "box", "bleue", w=.36), rail(470, 12, .42, "box", "bleue", "arc", w=.38),
    rail(376, 16, .55, "rail", "rouge", w=.07), rail(424, 15, .50, "box", "rouge", "arc", w=.27), rail(470, 16, .55, "rail", "rouge", w=.05),
    rail(376, 21, .70, "rail", "noire", w=.05), rail(424, 20, .85, "rail", "noire", "casse", w=.05), rail(472, 18, .65, "rail", "noire", "arc", w=.05)]
for nm, l in LINES.items():
    v, s = 6., 100.
    for m in sorted([m for m in MODS if m["ligne"] == nm], key=lambda m: m["s"]):
        v = roll(v, s, m["s"], l["tuck"] * (m["kind"] == "table"), l["cap"] if m["kind"] == "table" else 16.0)
        if m["kind"] != "table": print("%-6s s=%d %-4s %2d m  arrivée %.0f km/h" % (nm, m["s"], m["kind"], m["len"], v * 3.6)); s = m["s"] + m["len"]; continue
        r = [fly(m, q) for q in (v * .8, v, v * 1.15)]; j = fly(m, v, 4.5); vk = next((q for q in np.arange(5, 30, .1) if fly(m, q)[0] > m["gap"] + .3), 0)
        print("%-6s s=%d table %4.1f m, lèvre +%.1f, rupture +%.1f, fin à %.0f m | arrivée %.0f km/h, il faut %.0f | vol %s | sauté %.0f m %.1f s choc %.0f" % (nm, m["s"], m["gap"], m["lip"] - B(m["s"]), m["haut"], m["len"], v * 3.6, vk * 3.6, "  ".join("%.0f m %.1f s choc %.0f" % q[:3] for q in r), *j[:3])); s = m["s"] + r[1][0]; v = r[1][3] * .97
if PLAN: sys.exit()
# ---------------------------------------------------------------- terrain
H = np.zeros((4096, 4096))
for k in range(4): j, i = (k // 2) * 2048, (k % 2) * 2048; H[j:j + 2048, i:i + 2048] = np.fromfile(D + "/core_low_%d.f32" % k, "<f4").reshape(2048, 2048)
F = json.load(open(D + "/features.json"))
if any(p["id"] == "367871544" for p in F["pistes"]): sys.exit("le snowpark est déjà dans le terrain : repartir des données d'avant (git)")
H0 = H.copy(); tree = cKDTree(C); ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); END = (n - 1) / 2
def place(q):
    """(s, v) d'un point, et de combien il dépasse des deux bouts"""
    q = np.asarray(q, float); _, i = tree.query(q); o = q - C[i]; al = (o * F_[i]).sum(-1); return i / 2., (o * W_[i]).sum(-1), np.where(i == 0, np.maximum(-al, 0), np.where(i == n - 1, np.maximum(al, 0), 0))
i0, i1 = int((C[:, 0].min() - 70 - LO) / 2), int((C[:, 0].max() + 70 - LO) / 2); j0, j1 = int((C[:, 1].min() - 70 - LO) / 2), int((C[:, 1].max() + 70 - LO) / 2); JJ, II = np.mgrid[j0:j1, i0:i1]; Q = np.stack([LO + 2 * II + 1, LO + 2 * JJ + 1], -1).astype(float)
larg = lambda s: np.interp(s, [0, 70, 150, 640, 690, 740], [11, 11, HALF, HALF, 24, 17])      # étroit au départ (l'accès), large dans le parc, resserré à la sortie
s, v, out = place(Q); w = (1 - ss(larg(s), larg(s) + EDGE, np.abs(v))) * (out < .5) * ss(0, 24, s) * ss(0, 20, END - s); sl = (slice(j0, j1), slice(i0, i1))
H[sl] = H[sl] * (1 - w) + B(np.clip(s, 0, END)) * w; H = np.where(np.abs(H - H0) > .002, np.round(H * 1024) / 1024, H0); print("terrain : déblai max %.1f m, remblai max %.1f m" % ((H - H0).min(), (H - H0).max()))
dH = lambda q: map_coordinates(H - H0, [(np.asarray(q)[:, 1] - LO) / 2 - .5, (np.asarray(q)[:, 0] - LO) / 2 - .5], order=1)
# damage : même codage que les pistes (rouge = piste, distance signée à l'axe)
M = np.asarray(Image.open(D + "/core_mask_low.png").convert("RGBA")).copy(); on = (1 - ss(larg(s) - 3, larg(s) + 1, np.abs(v))) * (out < .5); M[sl][..., 0] = np.maximum(M[sl][..., 0], np.round(255 * on)); M[sl][..., 1] = np.round(M[sl][..., 1] * (1 - on)); Image.fromarray(M).save(D + "/core_mask_low.png")
g = np.fromfile(D + "/groom.f16", "<f2").reshape(2048, 2048, 2).copy(); a = (slice(j0 // 2, j1 // 2), slice(i0 // 2, i1 // 2)); J2, I2 = np.mgrid[a]; s2, v2, o2 = place(np.stack([LO + 4 * I2 + 2, LO + 4 * J2 + 2], -1)); k = (np.abs(v2) < larg(s2) + 6) & (o2 < .5) & (s2 > 14) & (s2 < END - 14); g[a][k] = np.stack([v2[k], np.ones(k.sum())], -1); g.astype("<f2").tofile(D + "/groom.f16")
# place nette : sapins, rochers, parois, sauts posés là avant
def drop(a, bad):
    m = len(a) - int(bad.sum()); hole = np.flatnonzero(bad[:m]); a = a.copy(); a[hole] = a[m:][~bad[m:]]; return a[:m]
def inside(q, r): s_, v_, o_ = place(q); return (np.abs(v_) < larg(s_) + r) & (o_ < .5)      # r : marge au-delà du bord
for f, c_, r in (("forest.f32", 3, 4), ("groves.f32", 3, 4), ("rocks.f32", 6, 4)):
    A = np.fromfile(D + "/" + f, "<f4").reshape(-1, c_); bad = inside(A[:, :2], r + (A[:, 2] if c_ == 6 else 0)); print(f, "retirés", bad.sum()); drop(A, bad).astype("<f4").tofile(D + "/" + f)
raw = open(D + "/cliffs.bin", "rb"); blocks = []; gone = 0
for _ in range(struct.unpack("<I", raw.read(4))[0]):
    m = struct.unpack("<I", raw.read(4))[0]; o = np.array(struct.unpack("<3f", raw.read(12))); V = np.frombuffer(raw.read(m * 12), "<f4").reshape(-1, 3).astype(float) + o; N_ = np.frombuffer(raw.read(m * 12), "<f4").reshape(-1, 3)
    near = np.abs(V[:, [0, 2]] - np.array([190, 1470])).max() < 700 or (np.abs(V[:, 0] - 190).min() < 420 and np.abs(V[:, 2] - 1470).min() < 260)
    if near: bad = np.repeat(inside(V[:, [0, 2]], EDGE).reshape(-1, 3).any(1), 3); gone += bad.sum() // 3; V, N_ = V[~bad], N_[~bad]; V[:, 1] += dH(V[:, [0, 2]]) if len(V) else 0
    if len(V): blocks.append(struct.pack("<I3f", len(V), *o) + (V - o).astype("<f4").tobytes() + N_.astype("<f4").tobytes())
open(D + "/cliffs.bin", "wb").write(struct.pack("<I", len(blocks)) + b"".join(blocks)); print("faces de paroi retirées", gone)
dump = lambda x, f: json.dump(x, open(D + "/" + f, "w"), separators=(",", ":"), ensure_ascii=False)
for f in ("sauts.json", "kickers.json"): K = json.load(open(D + "/" + f)); bad = inside([[k["x"], k["z"]] for k in K], 12); print(f, "retirés", bad.sum()); dump([k for k, b in zip(K, bad) if not b], f)
MO = json.load(open(D + "/monde.json")); q = np.array([[e[0], e[2]] for e in MO["etoiles"]]); up = dH(q); print("étoiles dans le parc", inside(q, 0).sum(), "; lieux", [(l["n"], l["k"]) for l in MO["lieux"] if inside([[l["x"], l["z"]]], 5)[0]])
for e, d in zip(MO["etoiles"], up): e[1] = round(e[1] + float(d), 2)
dump(MO, "monde.json")
F["pistes"].append({"id": "367871544", "name": "Snowpark", "diff": "park", "area": False, "pts": np.round(C[::12], 1).tolist() + [np.round(C[-1], 1).tolist()]}); dump(F, "features.json")
for k in range(4): j, i = (k // 2) * 2048, (k % 2) * 2048; H[j:j + 2048, i:i + 2048].astype("<f4").tofile(D + "/core_low_%d.f32" % k)
for m in MODS:
    m["v"] = LINES[m["ligne"]]["v"]; p_ = at(m["s"], m["v"]); m["x"], m["z"] = round(float(p_[0]), 3), round(float(p_[1]), 3); m["yaw"] = round(yaw(m["s"]), 5); m["P"] = [[round(float(a), 3), round(float(b), 3)] for a, b in m["P"]]
    for k in ("lip", "th", "La", "haut", "len", "gap"):
        if k in m: m[k] = round(float(m[k]), 3)
dump({"axe": [[round(float(a), 2), round(float(b), 2)] for a, b in C[::8]], "demi": [round(float(larg(q)), 1) for q in np.arange(0, n / 2, 4)], "lignes": {k: l["v"] for k, l in LINES.items()}, "modules": MODS}, "parc.json"); print("data/parc.json :", len(MODS), "modules")
