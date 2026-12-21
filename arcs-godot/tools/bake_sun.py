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
def bake(lv, n, half, first, reach, soft):
    c = (np.arange(n) + .5) / n * 2 * half - half; x, z = np.meshgrid(c, c); x = x.ravel(); z = z.ravel(); base = height(x, z) + first * .12
    def one(sn):
        az, el = np.radians(sn[0]), np.radians(sn[1]); dx, dz, tn = np.sin(az), -np.cos(az), np.tan(el); vis = np.ones(x.size, "f4"); t = first
        while t < reach:
            live = vis > 0; top = base[live] + tn * t
            if not live.any(): break
            h = height(x[live] + dx * t, z[live] + dz * t); vis[live] = np.minimum(vis[live], np.clip(.5 + (top - h) / (t * soft + first * .2), 0, 1)); t += max(first, t * .045)
        return (vis.reshape(n, n) * 255).astype("u1")
    with ThreadPoolExecutor(3) as ex: ch = list(ex.map(one, SUNS))
    Image.fromarray(np.dstack(ch)).save(os.path.join(d, "sun_%s.png" % lv), optimize=True); print(lv, [round(float(c.mean()) / 255, 2) for c in ch], flush=True)
bake("core", 1024, 2048., 6., 14000., .03); bake("mid", 1024, 8192., 20., 20000., .03); bake("far", 1024, 40960., 90., 40000., .03)
