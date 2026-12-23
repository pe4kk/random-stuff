#!/usr/bin/env python3
"""Lueur des fenêtres sur la neige au crépuscule : tache douce autour des immeubles (canal A du masque), une valeur tous les 4 m.
Usage : bake_glow.py data"""
import sys, os, json, numpy as np
from PIL import Image
from scipy.ndimage import convolve
D = sys.argv[1]
b = np.asarray(Image.open(D + "/core_mask_low.png").convert("RGBA"))[..., 3] / 255.0
n = 1024; k = b.shape[0] // n; b = b.reshape(n, k, n, k).mean((1, 3)); px = 4096.0 / n
r = int(22 / px) + 1; y, x = np.mgrid[-r:r + 1, -r:r + 1] * px; w = np.clip(1 - np.hypot(x, y) / 22.0, 0, 1); w *= 12.0 / w.sum()
g = 0.25 * convolve(b, w, mode="constant")
v = D + "/village.json"                                    # ronds de lumière sous les lampadaires (tools/make_village.py)
for x, z, _ in (json.load(open(v))["lampes"] if os.path.exists(v) else []):
    i, j = int((z + 2048) / px), int((x + 2048) / px); y0, x0 = max(0, i - 3), max(0, j - 3); q = np.mgrid[y0:min(n, i + 4), x0:min(n, j + 4)]
    g[y0:min(n, i + 4), x0:min(n, j + 4)] += 1.1 * np.clip(1 - np.hypot((q[1] + .5) * px - 2048 - x, (q[0] + .5) * px - 2048 - z) / 11.0, 0, 1) ** 1.6
Image.fromarray((255 * (1 - np.exp(-g))).round().astype(np.uint8)).save(D + "/glow.png")
