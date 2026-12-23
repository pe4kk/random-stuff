"""Champs de bosses des pistes qui en ont vraiment (étiquettes « mogul » et « non damée » d'OpenStreetMap, guides de ski).
Usage : python make_moguls.py data/  -> moguls.bin (PNG 4096², 1 m : L = hauteur sur 1,2 m, A = zone)
Un passage lisse reste toujours d'un côté."""
import numpy as np, sys, os, json
from scipy.ndimage import gaussian_filter, map_coordinates, distance_transform_edt
from PIL import Image, ImageDraw
d = sys.argv[-1]; rng = np.random.default_rng(4); M = 4096; TOP = 1.2
IDS = {"50118203": "Bois de l'Ours", "225831772": "Rouelles", "241935033": "Comborcière", "367871542": "Clair Blanc", "822124228": "Fond Blanc",
       "710263084": "Muguet (haut)", "682829747": "Malgovert", "819154052": "Malgovert", "1158361973": "Malgovert"}
ZONE = json.load(open(os.path.join(d, "zone.json"))) if os.path.exists(os.path.join(d, "zone.json")) else None
if ZONE: IDS = {p["id"]: p["name"] for p in json.load(open(os.path.join(d, "features.json")))["pistes"] if p["name"] in ZONE["mogul"] or p.get("bosses")}
h = gaussian_filter(np.fromfile(os.path.join(d, "core_steep.f32"), np.float32).reshape(2048, 2048).astype(float), 5)
H = lambda x, z: map_coordinates(h, [(np.atleast_1d(z) + 2048) / 2 - .5, (np.atleast_1d(x) + 2048) / 2 - .5], order=1)
feat = json.load(open(os.path.join(d, "features.json")))["pistes"]; kick = json.load(open(os.path.join(d, "kickers.json")))
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
# les autres pistes restent lisses, même là où elles croisent
im = Image.new("L", (2048, 2048), 0); dr = ImageDraw.Draw(im)
for p in feat:
    if not p["area"] and p["id"] not in IDS and p["name"] not in IDS.values(): dr.line([((x + 2048) / 2, (z + 2048) / 2) for x, z in p["pts"]], fill=255, width=1)
other = distance_transform_edt(np.asarray(im) < 128) * 2.0
out = np.zeros((M, M)); zone = np.zeros((M, M)); done = []
for p in feat:
    if p["id"] not in IDS or p["area"]: continue
    q = np.array(p["pts"], float)
    if H(*q[0]) < H(*q[-1]): q = q[::-1]
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; s = np.arange(0, L[-1], 1.0)
    c = np.stack([gaussian_filter(np.interp(s, L, q[:, k]), 7, mode="nearest") for k in (0, 1)], 1); t = np.gradient(c, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
    n = 0; side = 1.0 if len(done) % 2 else -1.0
    for r, s0 in enumerate(np.arange(4, L[-1] - 4, 5.6)):
        i = int(s0); w = np.array([-t[i][1], t[i][0]]) * side
        for v0 in np.arange(-14.5, 7.0, 4.3) + (2.15 if r % 2 else 0):
            j = int(np.clip(s0 + rng.uniform(-.7, .7), 0, len(c) - 1)); v = v0 + rng.uniform(-.5, .5); a = c[j] + np.array([-t[j][1], t[j][0]]) * side * v
            if np.abs(a).max() > 1975: continue
            e = 8.0; g = np.array([H(a[0] + e, a[1]) - H(a[0] - e, a[1]), H(a[0], a[1] + e) - H(a[0], a[1] - e)]).ravel() / (2 * e); sl = np.hypot(*g)
            k = smooth(.10, .22, sl) * smooth(18, 28, other[int((a[1] + 2048) / 2), int((a[0] + 2048) / 2)]) * smooth(8, 45, s0) * smooth(4, 60, L[-1] - s0)
            if kick: k *= smooth(25, 40, min(np.hypot(a[0] - q_["x"], a[1] - q_["z"]) for q_ in kick))
            if any(np.hypot(*(a - o)) < 3.0 for o in done) or k < .12: continue
            done.append(a); n += 1; f = -g / max(sl, 1e-6); f = f * .6 + t[j] * .4; f /= np.linalg.norm(f)
            x0, z0 = int(a[0] + 2048), int(a[1] + 2048); zz, xx = np.mgrid[max(0, z0 - 7):min(M, z0 + 8), max(0, x0 - 7):min(M, x0 + 8)]; dx = xx - 2048 - a[0]; dz = zz - 2048 - a[1]
            u = dx * f[0] + dz * f[1]; b = -dx * f[1] + dz * f[0]; th = np.arange(7) * 2 * np.pi / 7 + rng.uniform(-.25, .25, 7) + rng.uniform(0, 6.28)
            # bloc taillé : sept pans inclinés et un dessus presque plat, amont doux, aval plus raide
            rr = np.max([(np.cos(a_) * u / (3.9 if np.cos(a_) < 0 else 2.9) + np.sin(a_) * b / 2.6) * rng.uniform(.9, 1.1) for a_ in th], axis=0)
            sl_ = (zz, xx); out[sl_] = np.maximum(out[sl_], rng.uniform(.68, .92) * k * np.clip(np.minimum(1.45 * (1 - rr), .90 + .10 * (1 - rr)), 0, 1)); zone[sl_] = np.maximum(zone[sl_], k * np.clip((6.5 - np.hypot(u, b)) / 3, 0, 1))
    print("%-15s %4d m, %4d bosses" % (IDS[p["id"]], L[-1], n))
print("plus haute %.2f m, zone %.1f ha" % (out.max(), (zone > .3).sum() / 1e4))
Image.fromarray(np.stack([np.clip(out / TOP * 255 + .5, 0, 255), zone * 255], -1).astype(np.uint8), "LA").save(os.path.join(d, "moguls.bin"), "PNG", optimize=True)
