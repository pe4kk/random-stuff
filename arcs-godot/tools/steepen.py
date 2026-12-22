"""Raidit un peu les pentes déjà abruptes du relief réel, sans toucher au reste.
Usage : python steepen.py data/  -> core_steep.f32 (lu ensuite par make_lowpoly_terrain.py et make_moguls.py)
On fixe la pente voulue en chaque point, puis on cherche le relief qui s'en approche le plus (gradient conjugué, préconditionné par DCT).
Les pistes faciles, la Cachette (slalom chronométré), les bâtiments et les bords de la carte gardent leur forme : c'est le terrain autour qui absorbe la différence."""
import numpy as np, os, sys, json
from scipy.fft import dctn, idctn
from scipy.ndimage import gaussian_filter, distance_transform_edt
from PIL import Image, ImageDraw
d = sys.argv[-1]; N = 2048; C = 2.0
h = np.fromfile(os.path.join(d, "core_h.f32"), np.float32).reshape(N, N).astype(np.float64)
m = np.asarray(Image.open(os.path.join(d, "core_mask.png")).convert("RGBA")).astype(float) / 255
feat = json.load(open(os.path.join(d, "features.json")))
def line(keep):
    im = Image.new("L", (N, N), 0); dr = ImageDraw.Draw(im)
    for p in feat["pistes"]:
        if not p["area"] and keep(p): dr.line([((x + 2048) / 2, (z + 2048) / 2) for x, z in p["pts"]], fill=255, width=1)
    return distance_transform_edt(np.asarray(im) < 128) * C
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
easy = 1 - ss(14, 26, line(lambda q: q["diff"] in ("novice", "easy") or q["name"] == "Cachette")); hard = 1 - ss(14, 26, line(lambda q: q["diff"] not in ("novice", "easy", "freeride") and q["name"] != "Cachette"))
house = 1 - ss(6, 24, distance_transform_edt(m[..., 3] < .3) * C); g = np.arange(N); e = np.minimum(np.minimum.outer(g, g), np.minimum.outer(N - 1 - g, N - 1 - g)) * C; edge = 1 - ss(20, 160, e)
gz, gx = np.gradient(gaussian_filter(h, 3), C); a = np.degrees(np.arctan(np.hypot(gx, gz)))
# gain en degrés : rien sous 22°, le maximum entre 32° et 40°, plus rien sur les parois déjà verticales
off = 7.0 * ss(22, 32, a) * (1 - ss(40, 52, a)); red = 3.0 * ss(18, 26, a)
up = (off * (1 - hard) + red * hard) * (1 - easy) * (1 - house) * (1 - edge)
k = gaussian_filter(np.tan(np.radians(a + up)) / np.maximum(np.tan(np.radians(a)), 1e-3), 2)
# poids : un relief qui doit rester tel quel pèse lourd
w = 1 + 14 * np.maximum(easy, house) + 5 * hard; anchor = (1 / 220.0) ** 2 * (1 + 60 * np.maximum(edge, house * .5))
kx = (k[:, 1:] + k[:, :-1]) / 2; kz = (k[1:] + k[:-1]) / 2; wx = (w[:, 1:] + w[:, :-1]) / 2; wz = (w[1:] + w[:-1]) / 2
def div(px, pz):
    r = np.zeros((N, N)); r[:, :-1] -= px; r[:, 1:] += px; r[:-1] -= pz; r[1:] += pz; return r / C
A = lambda u: div(wx * np.diff(u, axis=1) / C, wz * np.diff(u, axis=0) / C) + anchor * u
b = div(wx * (kx - 1) * np.diff(h, axis=1) / C, wz * (kz - 1) * np.diff(h, axis=0) / C)
lam = (2 - 2 * np.cos(np.pi * g / N)) / C ** 2; P = (lam[:, None] + lam[None]) + anchor.mean(); sw = 1 / np.sqrt(w)
pre = lambda r: sw * idctn(dctn(sw * r, norm="ortho", workers=4) / P, norm="ortho", workers=4)
u = np.zeros((N, N)); r = b.copy(); z = pre(r); p = z.copy(); rz = (r * z).sum(); r0 = np.sqrt((b * b).sum())
for i in range(120):
    Ap = A(p); al = rz / (p * Ap).sum(); u += al * p; r -= al * Ap; q = np.sqrt((r * r).sum()) / r0
    if q < 3e-3: break
    z = pre(r); n = (r * z).sum(); p = z + n / rz * p; rz = n
u *= ss(0, 40, e)
o = h + u; o.astype(np.float32).tofile(os.path.join(d, "core_steep.f32"))
gz, gx = np.gradient(gaussian_filter(o, 3), C); a2 = np.degrees(np.arctan(np.hypot(gx, gz)))
print("%d itérations ; hauteur changée : %.1f m en moyenne, max %.1f m" % (i + 1, np.abs(u).mean(), np.abs(u).max()))
for lo, hi in ((0, 10), (10, 20), (20, 25), (25, 30), (30, 35), (35, 40), (40, 46), (46, 90)):
    q = (a >= lo) & (a < hi) & (e > 160); print("  pentes %2d-%2d° : %+.1f° en moyenne" % (lo, hi, (a2 - a)[q].mean()))
