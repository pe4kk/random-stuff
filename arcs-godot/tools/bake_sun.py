"""Ombres portées des montagnes, précalculées pour chaque ambiance (R clair, G doré, B crépuscule).
Usage : python (numpy, pillow) bake_sun.py data   -> data/sun_core.png, sun_mid.png, sun_far.png"""
import numpy as np, sys, os
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
d = sys.argv[1]
SUNS = [(230, 28), (250, 18), (262, 8)]        # azimut, hauteur : les mêmes que dans scripts/mood.gd
R = [(np.fromfile(os.path.join(d, n + "_low.f32"), "<f4").reshape(s, s), s, h) for n, s, h in (("core", 2048, 2048.), ("mid", 1024, 8192.), ("far", 2048, 40960.))]
def samp(k, x, z):
    a, s, h = R[k]; i = np.clip((x + h) / (2 * h) * s - .5, 0, s - 1.001); j = np.clip((z + h) / (2 * h) * s - .5, 0, s - 1.001)
    i0 = i.astype(np.int32); j0 = j.astype(np.int32); u = (i - i0).astype("f4"); v = (j - j0).astype("f4")
    return (a[j0, i0] * (1 - u) + a[j0, i0 + 1] * u) * (1 - v) + (a[j0 + 1, i0] * (1 - u) + a[j0 + 1, i0 + 1] * u) * v
def height(x, z):
    m = np.maximum(abs(x), abs(z)); out = samp(2, x, z)
    k = m < 8100; out[k] = samp(1, x[k], z[k]); k = m < 2030; out[k] = samp(0, x[k], z[k]); return out
def noise(x, z):
    def hsh(a, b):
        q0 = np.modf(np.abs(a * .1031) + 1e-9)[0]; q1 = np.modf(np.abs(b * .1031) + 1e-9)[0]; q2 = q0; e = q0 * (q1 + 33.33) + q1 * (q2 + 33.33) + q2 * (q0 + 33.33); return np.modf((q0 + q1 + 2 * e) * (q2 + e))[0]
    i, j = np.floor(x), np.floor(z); u, v = x - i, z - j; u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    return (hsh(i, j) * (1 - u) + hsh(i + 1, j) * u) * (1 - v) + (hsh(i, j + 1) * (1 - u) + hsh(i + 1, j + 1) * u) * v
OFF = (0., 0.)
def clouds(x, z):
    """ombres de nuages posées sur la montagne : de grandes masses sombres à bord net, étirées dans le sens du vent"""
    a = x * .8 + z * .6 + OFF[0]; b = z * .8 - x * .6 + OFF[1]
    n = noise(a / 330 + 40, b / 125 + 40) * .78 + noise(a / 90 + 9, b / 60 + 9) * .22; return .30 + .70 * np.clip((n - .385) / .045, 0, 1)
def pick():
    """décalage qui fait alterner soleil et ombre le long de Belvédère, Cachette et Mont-Blanc, départ au soleil"""
    import json; global OFF; best = -1e9; P = []
    for p in json.load(open(os.path.join(d, "features.json")))["pistes"]:
        if p["name"] in ("Belvédère", "Cachette", "Mont-Blanc") and not p["area"]:
            q = np.array(p["pts"], float); L = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; s = np.arange(0, L[-1], 20); P.append((p["name"], np.c_[np.interp(s, L, q[:, 0]), np.interp(s, L, q[:, 1])]))
    rg = np.random.default_rng(3)
    for t in range(700):
        o = OFF; OFF = tuple(rg.uniform(0, 9000, 2)); sc = 0
        for nm, q in P:
            v = clouds(q[:, 0], q[:, 1]) < .7; sc += (2 if nm == "Belvédère" else 1) * (min(5, np.abs(np.diff(v.astype(int))).sum() / 2) - 7 * abs(v.mean() - .24))
        if clouds(np.array([985.]), np.array([409.]))[0] < .9: sc -= 5
        if sc > best: best = sc
        else: OFF = o
    print("nuages", OFF, round(best, 1))
def bake(lv, n, half, first, reach, soft):
    c = (np.arange(n) + .5) / n * 2 * half - half; x, z = np.meshgrid(c, c); x = x.ravel(); z = z.ravel(); base = height(x, z) + first * .12
    def one(sn):
        az, el = np.radians(sn[0]), np.radians(sn[1]); dx, dz, tn = np.sin(az), -np.cos(az), np.tan(el); vis = np.ones(x.size, "f4"); t = first
        while t < reach:
            live = vis > 0; top = base[live] + tn * t
            if not live.any(): break
            h = height(x[live] + dx * t, z[live] + dz * t); vis[live] = np.minimum(vis[live], np.clip(.5 + (top - h) / (t * soft + first * .2), 0, 1)); t += max(first, t * .045)
        if lv != "far": vis *= clouds(x, z)
        return (vis.reshape(n, n) * 255).astype("u1")
    with ThreadPoolExecutor(3) as ex: ch = list(ex.map(one, SUNS))
    Image.fromarray(np.dstack(ch)).save(os.path.join(d, "sun_%s.png" % lv), optimize=True); print(lv, [round(float(c.mean()) / 255, 2) for c in ch], flush=True)
pick(); bake("core", 1024, 2048., 6., 14000., .03); bake("mid", 1024, 8192., 20., 20000., .03); bake("far", 1024, 40960., 90., 40000., .03)
