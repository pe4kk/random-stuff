"""Place les rochers à facettes là où le relief IGN est vraiment rocheux (pentes raides), hors des pistes, bâtiments et arbres.
Usage : python place_rocks.py data/   -> data/rocks.f32 : x, z, rayon, cap, inclinaison, type"""
import numpy as np, sys, os
from PIL import Image
d = sys.argv[-1]; N = 2048
h = np.fromfile(os.path.join(d, "core_low.f32"), np.float32).reshape(N, N); m = np.asarray(Image.open(os.path.join(d, "core_mask_low.png")).convert("RGBA")).astype(float) / 255
gz, gx = np.gradient(h, 2.0); slope = 1 - 1 / np.sqrt(1 + gx ** 2 + gz ** 2)
def grow(a, r):
    for ax in (0, 1):
        o = a.copy()
        for k in range(1, r + 1): o = np.maximum(o, np.maximum(np.roll(a, k, ax), np.roll(a, -k, ax)))
        a = o
    return a
steep = slope.copy(); near = grow((slope > 0.33).astype(float), 10)
rng = np.random.default_rng(4); out = []
def scatter(step, cond, rmin, rmax, clear):
    block = np.maximum(grow(m[..., 0], clear), grow(m[..., 3], clear)); g = np.arange(-2000, 2000, step)
    X, Z = np.meshgrid(g, g); X = X + rng.uniform(-.45, .45, X.shape) * step; Z = Z + rng.uniform(-.45, .45, Z.shape) * step
    I = np.clip(((X + 2048) / 2).astype(int), 0, N - 1); J = np.clip(((Z + 2048) / 2).astype(int), 0, N - 1)
    ok = cond(J, I, rng.random(X.shape)) & (block[J, I] < 0.06); n = ok.sum()
    r = rmin + (rmax - rmin) * rng.random(n) ** 2 ; r *= 0.75 + 1.1 * np.clip((slope[J, I][ok] - 0.25) / 0.25, 0, 1) if rmax > 4 else 1
    out.append(np.stack([X[ok], Z[ok], r, rng.uniform(0, 6.283, n), rng.uniform(-.25, .25, n), rng.integers(0, 4, n)], 1)); print("rochers", n)
scatter(9.5, lambda j, i, q: (steep[j, i] > 0.30) & (q < 0.8), 3.0, 8.0, 6)              # aiguilles et dalles des barres rocheuses
scatter(12, lambda j, i, q: (near[j, i] > 0) & (steep[j, i] < 0.30) & (q < 0.20), 0.8, 2.6, 4)   # éboulis au pied
scatter(26, lambda j, i, q: (m[j, i, 1] < 0.5) & (q < 0.22), 0.8, 3.0, 4)               # blocs isolés
np.concatenate(out).astype(np.float32).tofile(os.path.join(d, "rocks.f32"))
