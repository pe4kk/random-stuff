"""Taille le relief réel en facettes nettes (triangulation irrégulière), en gardant les pistes, routes et bâtiments lisses.
Usage : python make_lowpoly_terrain.py data/  -> core_low.f32, mid_low.f32, far_low.f32, core_tint.png, mid_tint.png (une teinte par facette)
Le jeu ET la physique lisent ces mêmes fichiers : ce qu'on voit est ce qu'on skie."""
import numpy as np, sys, os
from scipy.spatial import Delaunay
from scipy.ndimage import gaussian_filter, maximum_filter, minimum_filter, map_coordinates
from PIL import Image
d = sys.argv[-1]; rng = np.random.default_rng(11)
def facets(h, cell, coarse, fine, k_ridge, jag):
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
    y = y + rng.uniform(-1, 1, len(y)) * jag * np.clip((s - 0.25) / 0.15, 0, 1)
    T = Delaunay(np.stack([x, z], 1)); out = np.empty_like(h); tint = np.empty((n, n), np.uint8); col = rng.integers(0, 256, len(T.simplices)).astype(np.uint8)
    for j0 in range(0, n, 256):
        Z, X = np.mgrid[j0:min(n, j0 + 256), 0:n]; P = np.stack([X.ravel(), Z.ravel()], 1).astype(float); t = T.find_simplex(P)
        tr = T.transform[t]; b = np.einsum('nij,nj->ni', tr[:, :2], P - tr[:, 2]); v = y[T.simplices[t]]
        r = (b[:, 0] * v[:, 0] + b[:, 1] * v[:, 1] + (1 - b.sum(1)) * v[:, 2]).reshape(X.shape); out[j0:j0 + 256] = np.where(t.reshape(X.shape) < 0, h[j0:j0 + 256], r); tint[j0:j0 + 256] = col[t].reshape(X.shape)
    print(len(T.simplices), "facettes, écart moyen %.2f m, max %.1f m" % (np.abs(out - h).mean(), np.abs(out - h).max())); return out, tint
load = lambda f, n: np.fromfile(os.path.join(d, f), np.float32).reshape(n, n).astype(np.float64)
h = load("core_h.f32", 2048); m = np.asarray(Image.open(os.path.join(d, "core_mask.png")).convert("RGBA")).astype(float) / 255
c, tint = facets(h, 2.0, 8.5, 4.2, 0.7, 2.6)
soft = np.maximum(m[..., 0], (m[..., 3] > .3) * 1.0)                      # pistes et bâtiments : relief d'origine, raccord sur ~10 m
w = np.clip(gaussian_filter(maximum_filter(soft, 5), 2.2) * 1.5, 0, 1); w = w * w * (3 - 2 * w)
(c * (1 - w) + h * w).astype(np.float32).tofile(os.path.join(d, "core_low.f32")); Image.fromarray(tint).save(os.path.join(d, "core_tint.png"))
h = load("mid_h.f32", 1024); c, tint = facets(h, 16.0, 7.0, 4.0, 5.0, 9.0); c.astype(np.float32).tofile(os.path.join(d, "mid_low.f32")); Image.fromarray(tint).save(os.path.join(d, "mid_tint.png"))
h = load("far_h.f32", 2048); c, tint = facets(h, 40.0, 8.0, 5.0, 12.0, 14.0); c.astype(np.float32).tofile(os.path.join(d, "far_low.f32"))
