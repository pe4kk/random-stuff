"""Ombres portées des montagnes, précalculées pour chaque ambiance (R clair, G doré, B crépuscule).
Usage : python (numpy, pillow) bake_sun.py data   -> data/sun_core.png, sun_mid.png, sun_far.png"""
import numpy as np, sys, os
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
d = sys.argv[1]
SUNS = [(230, 28), (250, 18), (262, 8)]        # azimut, hauteur : les mêmes que dans scripts/mood.gd
Q = [np.fromfile(os.path.join(d, "core_low_%d.f32" % k), "<f4").reshape(2048, 2048) for k in range(4)]; AT = 2048.      # terrain de près : quatre quarts, centré en (2048, 2048)
R = [(np.block([Q[:2], Q[2:]]), 4096, 4096., AT)] + [(np.fromfile(os.path.join(d, n + "_low.f32"), "<f4").reshape(s, s), s, h, 0.) for n, s, h in (("mid", 1024, 8192.), ("far", 2048, 40960.))]
reach = lambda x, z: np.maximum(abs(x - AT), abs(z - AT))
def samp(k, x, z):
    a, s, h, o = R[k]; x = x - o; z = z - o; i = np.clip((x + h) / (2 * h) * s - .5, 0, s - 1.001); j = np.clip((z + h) / (2 * h) * s - .5, 0, s - 1.001)
    i0 = i.astype(np.int32); j0 = j.astype(np.int32); u = (i - i0).astype("f4"); v = (j - j0).astype("f4")
    return (a[j0, i0] * (1 - u) + a[j0, i0 + 1] * u) * (1 - v) + (a[j0 + 1, i0] * (1 - u) + a[j0 + 1, i0 + 1] * u) * v
def height(x, z):
    m = np.maximum(abs(x), abs(z)); out = samp(2, x, z)
    k = m < 8100; out[k] = samp(1, x[k], z[k]); k = reach(x, z) < 4078; out[k] = samp(0, x[k], z[k]); return out
def noise(x, z):
    def hsh(a, b):
        q0 = np.modf(np.abs(a * .1031) + 1e-9)[0]; q1 = np.modf(np.abs(b * .1031) + 1e-9)[0]; q2 = q0; e = q0 * (q1 + 33.33) + q1 * (q2 + 33.33) + q2 * (q0 + 33.33); return np.modf((q0 + q1 + 2 * e) * (q2 + e))[0]
    i, j = np.floor(x), np.floor(z); u, v = x - i, z - j; u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    return (hsh(i, j) * (1 - u) + hsh(i + 1, j) * u) * (1 - v) + (hsh(i, j + 1) * (1 - u) + hsh(i + 1, j + 1) * u) * v
OFF = (0., 0.)
def clouds(x, z):
    """ombres de nuages posées sur la montagne : de grandes masses sombres à bord net, étirées dans le sens du vent"""
    a = x * .8 + z * .6 + OFF[0]; b = z * .8 - x * .6 + OFF[1]
    n = noise(a / 330 + 40, b / 125 + 40) * .78 + noise(a / 90 + 9, b / 60 + 9) * .22; s = np.clip((n - .385) / .045, 0, 1)
    # au-delà du domaine, vues de loin, ces petites taches faisaient un camouflage : nuages cinq fois plus grands
    k = np.clip((reach(x, z) - 3998) / 1500, 0, 1); g = noise(a / 1900 + 40, b / 900 + 40) * .85 + noise(a / 500 + 9, b / 300 + 9) * .15
    return .29 + .71 * (s * (1 - k) + np.clip((g - .33) / .05, 0, 1) * k)
START = (985., 409.)
def relief(x, z, base, sn, first, reach, soft):
    """part de soleil visible par-dessus les montagnes"""
    az, el = np.radians(sn[0]), np.radians(sn[1]); dx, dz, tn = np.sin(az), -np.cos(az), np.tan(el); vis = np.ones(x.size, "f4"); t = first
    while t < reach:
        live = vis > 0; top = base[live] + tn * t
        if not live.any(): break
        h = height(x[live] + dx * t, z[live] + dz * t); vis[live] = np.minimum(vis[live], np.clip(.5 + (top - h) / (t * soft + first * .2), 0, 1)); t += max(first, t * .045)
    return vis
def light(x, z, vis):
    """montagnes x nuages, avec une clairière de soleil au départ et aux sommets de Cachette et du Mont-Blanc"""
    k = np.max([np.clip((150 - np.hypot(x - a, z - b)) / 60, 0, 1) for a, b in (START, (377, 807), (700, 400), (3750, 4110), (2340, 3750), (2850, 3770), (2100, 4310), (3270, 530), (900, 4280))], axis=0); return np.maximum(vis * clouds(x, z), k)
def pick():
    """décalage des nuages qui fait alterner soleil et ombre sur les pistes, ombre des montagnes comprise (heure dorée)"""
    import json; global OFF; best = -1e9; P = []
    for p in json.load(open(os.path.join(d, "features.json")))["pistes"]:
        if p["name"] in ("Belvédère", "Cachette", "Mont-Blanc") and not p["area"]:
            q = np.array(p["pts"], float); L = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; s = np.arange(0, L[-1], 20); x, z = np.interp(s, L, q[:, 0]), np.interp(s, L, q[:, 1])
            if len(s) > 4: P.append((p["name"], x, z, relief(x, z, height(x, z) + .72, SUNS[1], 6., 14000., .03)))
    def stat(x, z, r):
        v = light(x, z, r) < .5; e = np.flatnonzero(np.diff(np.r_[0, v.astype(int), 0])); runs = (e[1::2] - e[::2]) * 20 if len(e) else np.zeros(1); return v, runs
    rg = np.random.default_rng(3)
    for t in range(1500):
        o = OFF; OFF = tuple(rg.uniform(0, 9000, 2)); sc = 0
        for nm, x, z, r in P:
            v, runs = stat(x, z, r); w = len(v) / 40 * (2 if nm == "Belvédère" else 1); sc += w * (min(4, len(runs) * 40 / len(v)) * .3 - 7 * abs(v.mean() - .25) - np.maximum(runs - 160, 0).sum() / 150)
        if sc > best: best = sc
        else: OFF = o
    print("nuages", tuple(round(float(o)) for o in OFF), round(best, 1))
    for nm, x, z, r in P: v, runs = stat(x, z, r); print(" ", nm, len(v) * 20, "m, ombre du relief", round(float((r < .5).mean()), 2), "total", round(float(v.mean()), 2), "plus longue", int(runs.max()))
def bake(lv, n, half, first, reach, soft):
    c = (np.arange(n) + .5) / n * 2 * half - half + (AT if lv == "core" else 0); x, z = np.meshgrid(c, c); x = x.ravel(); z = z.ravel(); base = height(x, z) + first * .12
    def one(sn):
        vis = relief(x, z, base, sn, first, reach, soft)
        if lv != "far": vis = light(x, z, vis)
        return (vis.reshape(n, n) * 255).astype("u1")
    with ThreadPoolExecutor(3) as ex: ch = list(ex.map(one, SUNS))
    Image.fromarray(np.dstack(ch)).save(os.path.join(d, "sun_%s.png" % lv), optimize=True); print(lv, [round(float(c.mean()) / 255, 2) for c in ch], flush=True)
pick()
if len(sys.argv) < 3: bake("core", 2048, 4096., 6., 14000., .03)
bake("mid", 1024, 8192., 20., 20000., .03)
if len(sys.argv) < 3: bake("far", 1024, 40960., 90., 40000., .03)
