"""Les autres skieurs et les passagers des télésièges, tirés du skieur du joueur (même corps, mêmes habits, mêmes facettes, en plus léger).
Usage : 1) godot --headless --path . -s tools/bake_foule.gd -- DOSSIER   2) python (avec bpy) tools/make_foule.py DOSSIER data/foule.bin tools/assis.json   3) make_station.py
foule.bin : pour chaque maillage (près, loin), n sommets puis positions droites, écart penché à gauche, écart penché à droite (3 x f4), couleur + case de teinte (4 x u1)."""
import bpy, sys, glob, os, json, numpy as np
from mathutils.kdtree import KDTree
D, OUT, SIT = sys.argv[-3:]
FIX, JACKET, TRIM, PANTS, PTRIM, HELMET, SKI, BAG, HAIR = range(9)
def load(f):
    b = open(f, 'rb').read(); n, m = np.frombuffer(b, '<u4', 2); o = 8 + 4 * m
    return np.frombuffer(b, '<f4', n * 12, o).reshape(4, n, 3).astype(float), np.frombuffer(b, '<i4', m, 8).reshape(-1, 3), np.frombuffer(b, '<f4', n * 4, o + n * 48).reshape(n, 4)
PART = {os.path.basename(f)[:-4]: load(f) for f in sorted(glob.glob(D + '/*.bin'))}
def slots(nm, C):
    s = np.zeros(len(C), int); red = (C[:, 0] > .5) & (C[:, 1] < .2); pale = C[:, :3].min(1) > .8
    if nm[:5] in ('Veste', 'Manch'): s[:] = np.where(C[:, 3] > 0, TRIM, JACKET); C = np.repeat(C[:, :1], 4, 1)
    elif nm[:5] == 'Panta': s[:] = np.where(C[:, 3] > 0, PTRIM, PANTS); C = np.repeat(C[:, :1], 4, 1)
    elif nm[:5] == 'Gants': C = np.tile([.035, .036, .042, 1], (len(C), 1))
    elif nm[:5] == 'Casqu': s[pale | (C[:, 0] < .025)] = HELMET; s[red] = TRIM; C = np.where((pale | (C[:, 0] < .025))[:, None], np.where(pale, 1., .55)[:, None], C)
    elif nm[:3] == 'Ski': s[red] = SKI; C = np.where(red[:, None], 1., C)
    return s, np.clip(C[:, :3], 0, 1)
def thin(nm, want):
    """réduit une pièce à « want » triangles ; chaque sommet gardé retient son voisin d'origine, donc sa place dans les autres poses"""
    P, I, C = PART[nm]; U, inv = np.unique(np.round(P[0], 5), axis=0, return_inverse=True); inv = inv.ravel(); first = np.full(len(U), -1); first[inv[::-1]] = np.arange(len(inv))[::-1]
    T = inv[I]; T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])]
    me = bpy.data.meshes.new("t"); me.from_pydata(U.tolist(), [], T.tolist()); o = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True)
    if len(T) > want: m = o.modifiers.new("d", 'DECIMATE'); m.ratio = want / len(T); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
    V = np.array([v.co for v in o.data.vertices]); F = np.array([f.vertices for f in o.data.polygons]).reshape(-1, 3); bpy.data.objects.remove(o)
    kd = KDTree(len(U)); [kd.insert(q, i) for i, q in enumerate(U)]; kd.balance(); near = first[np.array([kd.find(q)[1] for q in V])]
    s, c = slots(nm, C); mid = V[F].mean(1); fk = KDTree(len(I)); [fk.insert(q, i) for i, q in enumerate(P[0][I].mean(1))]; fk.balance(); w = I[[fk.find(q)[1] for q in mid], 0]      # une teinte par facette
    X = np.stack([P[k][near] + (V - P[0][near] if k == 0 else 0) for k in range(4)])
    return X[:, F.ravel()], np.repeat(c[w], 3, 0), np.repeat(s[w], 3)
def rigid(A, B):
    a, b = A.mean(0), B.mean(0); u, _, v = np.linalg.svd((A - a).T @ (B - b)); d = np.diag([1, 1, np.sign(np.linalg.det(v.T @ u.T))]); R = v.T @ d @ u.T; return R, b - R @ a
def block(size, bev, col, slot, place, ref):
    """pièce ajoutée (sac, natte) : boîte biseautée, qui suit rigidement les sommets « ref » d'une pièce"""
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts: v.co = [v.co[i] * size[i] for i in range(3)]
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect='EDGES'); bmesh.ops.triangulate(bm, faces=bm.faces[:])
    V = np.array([v.co for f in bm.faces for v in f.verts]) @ place[0].T + place[1]; bm.free(); X = [V]
    for k in (1, 2, 3): R, t = rigid(ref[0], ref[k]); X.append(V @ R.T + t)
    return np.stack(X), np.tile(col, (len(V), 1)).astype(float), np.full(len(V), slot)
V0 = PART['Veste_0'][0]; core = np.abs(V0[0][:, 0]) < .15; ax = np.linalg.svd(V0[0][core] - V0[0][core].mean(0))[2][0]; ax = ax * np.sign(ax[1]); side = np.array([1., 0, 0]); ax -= side * ax[0]; ax /= np.linalg.norm(ax); front = np.cross(side, ax); BASE = np.stack([side, ax, front], 1)
c0 = V0[0][core].mean(0); back = ((V0[0][core] - c0) @ front).min(); CG = PART['Cagoule_0'][0]
def extras(near):
    o = c0 + ax * .06 + front * (back - .055); E = [block((.29, .40, .15), .035, (1, 1, 1), BAG, (BASE, o), V0[:, core])]
    if near:
        E += [block((.22, .16, .07), .02, (.75, .75, .75), BAG, (BASE, o - front * .10 - ax * .07), V0[:, core]), block((.30, .10, .17), .035, (.55, .55, .55), BAG, (BASE, o + ax * .17), V0[:, core])]
        for s in (-.10, .10): E.append(block((.035, .34, .015), .004, (.30, .30, .30), BAG, (BASE, c0 + ax * .10 + side * s + front * (((V0[0][core] - c0) @ front).max() * .93)), V0[:, core]))
        n = CG[0]; nk = n[n[:, 2] < np.percentile(n[:, 2], 8)].mean(0)
        for i in range(4): E.append(block((.045 - .006 * i, .085, .04 - .006 * i), .012, (.9 + .1 * (i % 2),) * 3, HAIR, (BASE, nk + np.array([0, -.03 - .062 * i, -.012 - .022 * i + .006 * i * i])), CG))
    return E
def build(plan, near):
    L = [thin(nm, w) for nm, w in plan.items() if w and nm in PART] + (extras(near) if near is not None else []); return np.concatenate([l[0] for l in L], 1), np.concatenate([l[1] for l in L]), np.concatenate([l[2] for l in L])
two = lambda a, w: {a.replace('#', str(s)): w for s in (0, 1)}
NEAR = {'Cagoule_0': 110, 'Casque_0': 520, 'Gants_0': 130, 'Gants_1': 130, 'Manches_0': 460, 'Masque_0': 110, 'Masque_1': 110, 'Pantalon_0': 560, 'Veste_0': 900, **two('Ski#_1', 330), **two('Ski#_0', 90), **two('Ski#_2', 60), 'Chaussure_r0_0': 170, 'Chaussure_l1_0': 170, 'Tige_r0_0': 170, 'Tige_l1_0': 170, **two('Baton#_0', 190)}
FAR = {'Casque_0': 60, 'Gants_0': 14, 'Gants_1': 14, 'Manches_0': 70, 'Masque_1': 16, 'Pantalon_0': 90, 'Veste_0': 130, **two('Ski#_1', 30), 'Tige_r0_0': 24, 'Tige_l1_0': 24, **two('Baton#_0', 16)}
SEAT = {'Cagoule_0': 40, 'Casque_0': 130, 'Gants_0': 30, 'Gants_1': 30, 'Manches_0': 130, 'Masque_1': 40, 'Pantalon_0': 200, 'Veste_0': 260, **two('Ski#_1', 60), 'Chaussure_r0_0': 40, 'Chaussure_l1_0': 40, 'Tige_r0_0': 40, 'Tige_l1_0': 40}
with open(OUT, 'wb') as f:
    f.write(np.uint32(2).tobytes())
    for plan, near in ((NEAR, True), (FAR, False)):
        X, c, s = build(plan, near); n = X.shape[1]; print("foule", n // 3, "triangles"); f.write(np.uint32(n).tobytes()); f.write(X[0].astype('<f4').tobytes()); f.write((X[1] - X[0]).astype('<f4').tobytes()); f.write((X[2] - X[0]).astype('<f4').tobytes())
        f.write(np.concatenate([np.round(np.clip(c, 0, 1) ** (1 / 2.2) * 255), s[:, None]], 1).astype('u1').tobytes())
X, c, s = build(SEAT, None); P = X[3]; pz = PART['Pantalon_0'][0][3]; hip = pz[pz[:, 2] < pz[:, 2].min() + .22]; drop = hip[:, 1].min(); rear = pz[:, 2].min()
Q = np.stack([P[:, 0], -(P[:, 2] - rear) + .20, P[:, 1] - drop - 2.325], 1); print("assis", len(P) // 3)
json.dump({"p": np.round(Q, 4).ravel().tolist(), "c": np.round(c[::3], 3).tolist(), "s": s[::3].tolist()}, open(SIT, 'w'), separators=(',', ':'))
