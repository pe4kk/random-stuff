#!/usr/bin/env python3
"""Une zone du domaine (carré de 4 096 m) à partir du relief IGN et d'OpenStreetMap, au format attendu par steepen.py, make_lowpoly_terrain.py, etc.
Usage : build_zone.py ZONE/raw DOSSIER_OSM ox oz ZONE      (ox, oz : centre de la zone dans le repère du jeu)
raw : core_mnt.bil et core_mns.bil (tools/fetch_zone.sh). Même recette que arcs-ski/tools/build_data.py et prepare.py, repère local à la zone.
Sorties : core_h.f32, trees.f32, core_mask.png, groom.f32, features.json"""
import glob, json, os, sys, xml.etree.ElementTree as ET, numpy as np
from math import *
from PIL import Image, ImageDraw
from scipy import ndimage as nd
RAW, OSM, OX, OZ, OUT = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
N, HALF, CELL = 2048, 2048.0, 2.0
def local(lon, lat):
    """WGS 84 -> Lambert 93 -> mètres dans la zone (x est, z sud)"""
    e = 0.08181919104281579; n = 0.7256077650532670; C = 11754255.4261; ys = 12655612.0499; la = radians(lat)
    L = log(tan(pi / 4 + la / 2) * ((1 - e * sin(la)) / (1 + e * sin(la))) ** (e / 2)); r = C * exp(-n * L); g = n * radians(lon - 3)
    return [round(700000 + r * sin(g) - 996300 - OX, 2), round(-(ys - r * cos(g) - 6506100) - OZ, 2)]
nodes, ntags, ways = {}, {}, {}
for f in sorted(glob.glob(OSM + "/*.osm")):
    r = ET.parse(f).getroot()
    for q in r.iter("node"):
        nodes[q.get("id")] = (float(q.get("lon")), float(q.get("lat"))); t = {a.get("k"): a.get("v") for a in q.findall("tag")}
        if t: ntags[q.get("id")] = t
    for w in r.iter("way"): ways[w.get("id")] = ({a.get("k"): a.get("v") for a in w.findall("tag")}, [q.get("ref") for q in w.findall("nd")])
load = lambda k: np.fromfile(os.path.join(RAW, k), "<f4").reshape(N, N).astype(float)
mnt, mns = load("core_mnt.bil"), load("core_mns.bil"); canopy = np.clip(mns - mnt, 0, 45)
zz = np.array([[0]]); alt = mnt
gz, gx = np.gradient(nd.gaussian_filter(mnt, 1.5), CELL); wall = np.hypot(gx, gz) > 1.15
canopy[(mnt > 2350) | wall] = np.minimum(canopy[(mnt > 2350) | wall], 0)      # au-dessus de la limite des arbres, un écart de surface est un rocher ou un glacier, pas un sapin
F = {k: [] for k in ("pistes", "lifts", "buildings", "funiculars", "places", "pois", "roads", "farBuildings")}
for i, (t, refs) in ways.items():
    c = [nodes[q] for q in refs if q in nodes]
    if len(c) < 2: continue
    kind = ("piste:type" in t and t["piste:type"] == "downhill") or t.get("aerialway") in ("chair_lift", "drag_lift", "gondola", "platter", "t-bar", "cable_car", "mixed_lift") or "building" in t or "highway" in t
    if not kind or t.get("piste:type") in ("nordic", "skitour", "hike", "sled", "sleigh", "playground"): continue
    p = [local(*q) for q in c]
    if not any(abs(x) < HALF + 200 and abs(z) < HALF + 200 for x, z in p): continue
    if t.get("piste:type") == "downhill": F["pistes"].append({"id": i, "name": t.get("name") or t.get("piste:name") or "", "diff": {"extreme": "expert"}.get(t.get("piste:difficulty", "easy"), t.get("piste:difficulty", "easy")), "area": t.get("area") == "yes" or (p[0] == p[-1] and len(p) > 3), "pts": p, "bosses": t.get("piste:grooming") == "mogul" or t.get("mogul") == "yes"})
    elif t.get("aerialway", "station") not in ("station", "pylon", "goods", "zip_line", "magic_carpet"): F["lifts"].append({"id": i, "name": t.get("name", ""), "type": t["aerialway"], "pts": p})
    elif "building" in t and all(abs(x) < HALF and abs(z) < HALF for x, z in p): F["buildings"].append({"pts": p, "levels": t.get("building:levels")})
    elif t.get("highway") in ("primary", "secondary", "tertiary", "unclassified", "residential", "service") and t.get("tunnel") != "yes": F["roads"].append({"kind": t["highway"], "pts": p})
for i, t in ntags.items():
    p = local(*nodes[i])
    if max(abs(p[0]), abs(p[1])) > HALF: continue
    if t.get("name") and "place" in t: F["places"].append({"name": t["name"], "kind": t["place"], "p": p})
    elif t.get("name") and t.get("natural") in ("peak", "saddle"): F["places"].append({"name": t["name"], "kind": t["natural"], "p": p})
    elif t.get("name") and (t.get("amenity") in ("restaurant", "bar", "cafe") or t.get("tourism") in ("hotel", "viewpoint", "alpine_hut")): F["pois"].append({"name": t["name"], "kind": t.get("amenity") or t.get("tourism"), "p": p})
px = lambda q: ((q[0] + HALF) / CELL - .5, (q[1] + HALF) / CELL - .5)
im = Image.new("L", (N, N), 0); dr = ImageDraw.Draw(im); W = {"novice": 30, "easy": 30, "intermediate": 28, "advanced": 24, "expert": 20, "freeride": 0}
for p in F["pistes"]:
    q = [px(a) for a in p["pts"]]
    if p["area"]:
        if len(q) > 2: dr.polygon(q, fill=255)
        continue
    w = int(W.get(p["diff"], 26) / CELL)
    if w == 0: continue
    dr.line(q, fill=255, width=w, joint="curve"); [dr.ellipse([a - w / 2, b - w / 2, a + w / 2, b + w / 2], fill=255) for a, b in q]
piste = np.clip(nd.gaussian_filter(np.asarray(im, float) / 255, 3) * 1.6, 0, 1); piste[canopy > 6] *= .15; piste = nd.gaussian_filter(piste, 1.5)
bi = Image.new("L", (N, N), 0); db = ImageDraw.Draw(bi); [db.polygon([px(q) for q in b["pts"]], fill=255) for b in F["buildings"] if len(b["pts"]) > 2]; bm = np.asarray(bi) > 0; bd = nd.binary_dilation(bm, iterations=3)
out = []
for b in F["buildings"]:
    p = b["pts"][:-1] if b["pts"][0] == b["pts"][-1] else b["pts"]; q = np.array([px(a) for a in p])
    if len(p) < 3: continue
    c0, r0 = q.min(0).astype(int).clip(0, N - 1); c1, r1 = (q.max(0) + 1).astype(int).clip(0, N - 1)
    if c1 <= c0 or r1 <= r0: continue
    k = Image.new("L", (c1 - c0 + 1, r1 - r0 + 1), 0); ImageDraw.Draw(k).polygon([(a - c0, z - r0) for a, z in q], fill=1); k = np.asarray(k) > 0; s = np.clip(mns - mnt, 0, 45)[r0:r1 + 1, c0:c1 + 1][k]
    if s.size == 0: continue
    h = float(np.percentile(s, 70))
    try: h = max(h, float(b["levels"] or 0) * 3)
    except ValueError: pass
    out.append({"pts": p, "h": round(max(3., min(h, 45.)), 1), "base": round(float(mnt[r0:r1 + 1, c0:c1 + 1][k].min()), 1)})
F["buildings"] = out
h = nd.gaussian_filter(mnt, 1.2) * (1 - piste) + nd.gaussian_filter(mnt, 5.0) * piste + .6 - piste * .4; wb = np.clip(nd.gaussian_filter(bd.astype(float), 2.5) * 1.5, 0, 1); h = h * (1 - wb) + (nd.gaussian_filter(mnt, 1.5) + .3) * wb
h.astype("<f4").tofile(OUT + "/core_h.f32")
cs = nd.gaussian_filter(canopy, .8); tops = (cs == nd.maximum_filter(cs, 3)) & (cs > 3) & ~bd & (piste < .35); r, c = np.nonzero(tops); rng = np.random.default_rng(42)
T = np.stack([(c + .5) * CELL - HALF + rng.uniform(-.8, .8, c.size), (r + .5) * CELL - HALF + rng.uniform(-.8, .8, c.size), cs[r, c]], 1); T.astype("<f4").tofile(OUT + "/trees.f32")
M = np.zeros((N, N, 4), np.uint8); M[..., 0] = piste * 255; M[..., 1] = np.clip(nd.gaussian_filter((canopy > 2.5).astype(float), 1.5) * 255, 0, 255); M[..., 3] = np.clip(nd.gaussian_filter(nd.binary_dilation(bm).astype(float), .8) * 255, 0, 255); Image.fromarray(M).save(OUT + "/core_mask.png")
# distance signée à l'axe (bandes de dameuse)
G, R = 1024, 42.0; cell = 4.0; best = np.full((G, G), 1e9, np.float32); o_ = np.zeros((G, G, 2), np.float32); xs = -HALF + (np.arange(G) + .5) * cell
for p in F["pistes"]:
    if p["area"] or p["diff"] == "freeride": continue
    q = np.array(p["pts"], float)
    for _ in range(3): a, b = q[:-1], q[1:]; q = np.vstack([q[:1], np.stack([a * .75 + b * .25, a * .25 + b * .75], 1).reshape(-1, 2), q[-1:]])
    for (ax, az), (bx, bz) in zip(q, q[1:]):
        ex, ez = bx - ax, bz - az; L2 = ex * ex + ez * ez
        if L2 < 1e-6: continue
        i0, i1 = max(0, int((min(ax, bx) - R + HALF) / cell)), min(G - 1, int((max(ax, bx) + R + HALF) / cell) + 1); j0, j1 = max(0, int((min(az, bz) - R + HALF) / cell)), min(G - 1, int((max(az, bz) + R + HALF) / cell) + 1)
        if i1 < i0 or j1 < j0: continue
        X, Z = np.meshgrid(xs[i0:i1 + 1], xs[j0:j1 + 1]); u = np.clip(((X - ax) * ex + (Z - az) * ez) / L2, 0, 1); d = np.hypot(ax + ex * u - X, az + ez * u - Z); s = best[j0:j1 + 1, i0:i1 + 1]; k = (d < R) & (d < s); s[k] = d[k]; v = o_[j0:j1 + 1, i0:i1 + 1]; v[..., 0][k] = (((X - ax) * ez - (Z - az) * ex) / sqrt(L2))[k]; v[..., 1][k] = 1
o_.tofile(OUT + "/groom.f32"); json.dump(F, open(OUT + "/features.json", "w"), separators=(",", ":"))
print("alt. %.0f-%.0f m," % (h.min(), h.max()), len(T), "arbres,", {k: len(v) for k, v in F.items()})
