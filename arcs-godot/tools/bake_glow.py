#!/usr/bin/env python3
"""Lueur des fenêtres sur la neige au crépuscule : tache douce autour des immeubles (canal A du masque), une valeur tous les 4 m.
Usage : bake_glow.py data"""
import sys, numpy as np
from PIL import Image
from scipy.ndimage import convolve
D = sys.argv[1]
b = np.asarray(Image.open(D + "/core_mask_low.png").convert("RGBA"))[..., 3] / 255.0
n = 1024; k = b.shape[0] // n; b = b.reshape(n, k, n, k).mean((1, 3)); px = 4096.0 / n
r = int(22 / px) + 1; y, x = np.mgrid[-r:r + 1, -r:r + 1] * px; w = np.clip(1 - np.hypot(x, y) / 22.0, 0, 1); w *= 12.0 / w.sum()
Image.fromarray((255 * (1 - np.exp(-0.25 * convolve(b, w, mode="constant")))).round().astype(np.uint8)).save(D + "/glow.png")
