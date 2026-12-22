# Volume de collision des quatre rochers : distance signée à la surface, sur une grille régulière.
# usage : python make_sdf.py models/nature.glb data/rocks_sdf.f32   (numpy)
import json, struct, sys
import numpy as np
STEP, LO, N = 0.08, np.array([-1.76, -1.04, -1.76]), np.array([45, 38, 45])      # repris dans scripts/rocks.gd

raw = open(sys.argv[1], 'rb').read()
jl, = struct.unpack('<I', raw[12:16]); g = json.loads(raw[20:20 + jl]); blob = raw[28 + jl:]
def acc(i):
    a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; dt = {5126: '<f4', 5123: '<u2', 5125: '<u4'}[a['componentType']]; k = {'SCALAR': 1, 'VEC3': 3}[a['type']]
    return np.frombuffer(blob, dt, a['count'] * k, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, k)
def tris(name):
    m = g['meshes'][next(n['mesh'] for n in g['nodes'] if n.get('name') == name)]
    return np.concatenate([acc(p['attributes']['POSITION'])[acc(p['indices']).ravel()].reshape(-1, 3, 3) for p in m['primitives']]).astype(float)

def dist(P, T):                       # distance point-triangle, par lots
    best = np.full(len(P), 1e9)
    for a, b, c in T:
        ab, ac, ap = b - a, c - a, P - a
        n = np.cross(ab, ac); nn = n @ n
        if nn < 1e-14: continue
        w = np.cross(ab, ap) @ n / nn; v = np.cross(ap, ac) @ n / nn
        d = np.where((v >= 0) & (w >= 0) & (v + w <= 1), np.abs(ap @ n) / np.sqrt(nn), 1e9)
        for p, q in ((a, b), (b, c), (c, a)):
            e = q - p; t = np.clip((P - p) @ e / (e @ e), 0, 1); d = np.minimum(d, np.linalg.norm(P - p - t[:, None] * e, axis=1))
        best = np.minimum(best, d)
    return best
def winding(P, T):                    # nombre de tours : vrai volume même si deux blocs s'interpénètrent
    s = np.zeros(len(P))
    for a, b, c in T:
        A, B, C = a - P, b - P, c - P; la, lb, lc = (np.linalg.norm(x, axis=1) for x in (A, B, C))
        s += 2 * np.arctan2(np.einsum('ij,ij->i', A, np.cross(B, C)), la * lb * lc + (A * B).sum(1) * lc + (B * C).sum(1) * la + (C * A).sum(1) * lb)
    return s / (4 * np.pi)
gx = np.stack(np.meshgrid(*[LO[i] + STEP * np.arange(N[i]) for i in range(3)], indexing='ij'), -1).reshape(-1, 3)
out = []
for k in range(4):
    T = tris('Roche%d' % k); w = winding(gx, T); ins = np.abs(w) > .5; d = dist(gx, T); d[ins] *= -1
    print('Roche%d : %d faces, %.1f %% dedans, tours entiers à %.3f près' % (k, len(T), 100 * ins.mean(), np.abs(w - np.round(w))[d > .02].max()), T.min((0, 1)), T.max((0, 1)))
    out.append(d.astype('<f4'))
np.concatenate(out).tofile(sys.argv[2])
