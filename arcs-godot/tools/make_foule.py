"""Les autres skieurs et les passagers des télésièges, tirés du skieur du joueur : même corps, mêmes tissus simulés, en plus léger.
Usage : 1) godot --headless --path . -s tools/bake_foule.gd -- DOSSIER   2) python (avec bpy) tools/make_foule.py DOSSIER data/foule.bin tools/assis.json   3) make_station.py
foule.bin : nombre de maillages (près, moyen, loin), puis pour chacun n sommets et m indices ; positions et normales droites (3 x f4), écarts penché à gauche et à droite (4 x f2),
normales penchées (2 octaèdres, 4 x f2), patron (2 x f4), couleur + case de teinte (4 x u1), indices (i4)."""
import bpy, bmesh, sys, glob, os, json, math, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
D, OUT, SIT = sys.argv[-3:]
FIX, JACKET, TRIM, PANTS, PTRIM, HELMET, SKI, BAG, HAIR, HOOD, HOODBAG, LENS, COLLAR = range(13)
def load(f):
    b = open(f, 'rb').read(); n, m = np.frombuffer(b, '<u4', 2); o = 8 + 4 * m
    return np.frombuffer(b, '<f4', n * 24, o).reshape(4, 2, n, 3).astype(float), np.frombuffer(b, '<i4', m, 8).reshape(-1, 3), np.frombuffer(b, '<f4', n * 6, o + n * 96).reshape(n, 6).astype(float)
PART = {os.path.basename(f)[:-4]: load(f) for f in sorted(glob.glob(D + '/*.bin'))}
SLOT = {'Veste': JACKET, 'Col': COLLAR, 'Capuche': HOOD, 'Capuchesac': HOODBAG, 'Pantalon': PANTS, 'Sac': BAG}
def tinte(nm, C):
    """case de teinte et couleur de chaque sommet"""
    k = nm.split('_')[0]; rgb = C[:, :3].copy(); near = lambda c, e=.004: np.abs(rgb - c).max(1) < e
    if k in SLOT: return np.full(len(C), SLOT[k]), np.clip(rgb, 0, 1)
    s = np.zeros(len(C), int); coque, bande = near((.009, .0095, .012)), near((.030, .031, .036))
    if k == 'Gants': rgb[:] = .030 * (.5 + .5 * rgb[:, :1])
    elif k == 'Cagoule': rgb[:] = .035
    elif k == 'Casque': s[coque] = HELMET; s[bande] = TRIM; rgb[coque | bande] = 1
    elif k == 'Masque': s[C[:, 3] == 1] = LENS
    elif k[:3] == 'Ski': s[C[:, 3] == 2] = SKI
    elif k[:4] in ('Chau', 'Tige'): s[coque] = HELMET; rgb[coque] = .55
    elif k[:5] == 'Baton': s[bande] = TRIM; rgb[bande] = .8
    return s, np.clip(rgb, 0, 1)
def thin(nm, want):
    """réduit une pièce à « want » triangles ; chaque sommet gardé reprend, par sa place sur le modèle fin, ses autres poses, ses normales et son patron"""
    X, I, C = PART[nm]; P = X[:, 0]; U, inv = np.unique(np.round(P[0], 5), axis=0, return_inverse=True); inv = inv.ravel(); T = inv[I]; ok = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2]); T = T[ok]; I = I[ok]; slot, rgb = tinte(nm, C)
    _, keep = np.unique(np.sort(T, 1), axis=0, return_index=True); T, I = T[keep], I[keep]
    me = bpy.data.meshes.new("t"); me.from_pydata(U.tolist(), [], T.tolist()); uv = me.uv_layers.new(name="u"); uv.data.foreach_set("uv", C[I.ravel(), 4:6].astype(np.float32).ravel())
    for q in range(13): me.materials.append(None)
    me.polygons.foreach_set("material_index", slot[I[:, 0]].astype(np.int32)); me.update()
    o = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True)
    if len(T) > want: m = o.modifiers.new("d", 'DECIMATE'); m.ratio = want / len(T); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
    me = o.data; V = np.array([v.co for v in me.vertices]); F = np.array([p.vertices for p in me.polygons]).reshape(-1, 3); uvs = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2); sl = np.array([p.material_index for p in me.polygons]); bpy.data.objects.remove(o)
    bv = BVHTree.FromPolygons([Vector(u) for u in U], T.tolist()); a = V[F]; fn = np.cross(a[:, 2] - a[:, 0], a[:, 1] - a[:, 0]); fn /= np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None]      # Godot tourne les faces dans le sens horaire
    # normales reprises coin par coin : la face d'origine du même côté, pour garder arêtes vives et ourlets
    vi = F.ravel(); cor = V[vi]; mid = np.repeat(a.mean(1), 3, 0); q = cor * .94 + mid * .06; n0 = np.repeat(fn, 3, 0); Y = np.zeros((4, 2, len(vi), 3)); col = np.zeros((len(vi), 3))
    for i in range(len(vi)):
        best = None
        for co, n, f, d in [bv.find_nearest(Vector(q[i]))]: best = f
        t = I[best]; A = P[0][t]; e = np.linalg.lstsq(np.stack([A[1] - A[0], A[2] - A[0]], 1), cor[i] - A[0], rcond=None)[0]; w = np.clip([1 - e.sum(), e[0], e[1]], -.3, 1.3); w /= w.sum(); Y[:, :, i] = np.einsum('k,pckx->pcx', w, X[:, :, t]); w = np.clip(w, 0, 1); w /= w.sum(); col[i] = w @ rgb[t]
        if n0[i] @ X[0, 1][t[0]] < -.2: Y[:, 1, i] *= -1 if nm.split('_')[0] in ('Veste', 'Pantalon') else 1
    d = cor - Y[0, 0]; Y[:, 0] += d if len(T) <= want else 0; Y[0, 0] = cor; Y[:, 1] /= np.maximum(np.linalg.norm(Y[:, 1], axis=2), 1e-9)[:, :, None]
    return Y, uvs, col, np.repeat(sl, 3)
def rigid(A, B):
    a, b = A.mean(0), B.mean(0); u, _, v = np.linalg.svd((A - a).T @ (B - b)); d = np.diag([1, 1, np.sign(np.linalg.det(v.T @ u.T))]); R = v.T @ d @ u.T; return R, b - R @ a
def braid():
    """natte : torsade de mèches sous le casque, suit la tête"""
    CG = PART['Cagoule_0'][0][:, 0]; n = CG[0]; nk = n[n[:, 2] < np.percentile(n[:, 2], 8)].mean(0); bm = bmesh.new()
    for i in range(9):
        r = .021 * (1 - .055 * i) * (1.0 if i < 8 else .7); s = (-1) ** i; b = bmesh.ops.create_uvsphere(bm, u_segments=9, v_segments=6, radius=1)
        for v in b['verts']: v.co = Vector((v.co.x * r * .95 + s * .009, v.co.y * .026, v.co.z * r * .8)) + Vector((0, -.012 - .031 * i, -.004 - .013 * i + .0009 * i * i))
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.normal_update(); V = np.array([v.co for f in bm.faces for v in f.verts]) + nk; N = np.array([v.normal for f in bm.faces for v in f.verts]); V = V.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3); N = N.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3); bm.free(); Y = [[V, N]]
    for k in (1, 2, 3): R, t = rigid(CG[0], CG[k]); Y.append([V @ R.T + t, N @ R.T])
    c = np.repeat((.75 + .25 * np.sin(V[:, 0] * 900 + V[:, 1] * 300))[:, None], 3, 1); return np.array(Y), np.zeros((len(V), 2)), c, np.full(len(V), HAIR)
def build(plan, hair):
    L = [thin(nm, w) for nm, w in plan.items() if w and nm in PART] + ([braid()] if hair else []); return np.concatenate([l[0] for l in L], 2), np.concatenate([l[1] for l in L]), np.concatenate([l[2] for l in L]), np.concatenate([l[3] for l in L])
two = lambda a, w: {a.replace('#', str(s)): w for s in (0, 1)}
def plan(k, small=1.):
    p = {'Veste_0': 4200, 'Col_0': 420, 'Capuche_0': 900, 'Capuchesac_0': 1000, 'Sac_0': 2200, 'Pantalon_0': 3400, 'Gants_0': 520, 'Gants_1': 520, 'Cagoule_0': 200, 'Casque_0': 900, 'Masque_0': 300, 'Masque_1': 160, **two('Ski#_1', 420), **two('Ski#_0', 160), **two('Ski#_2', 120),
         'Chaussure_r0_0': 420, 'Chaussure_l1_0': 420, 'Tige_r0_0': 420, 'Tige_l1_0': 420, 'Tige_r0_1': 60, 'Tige_l1_1': 60, **two('Baton#_0', 380)}
    return {a: max(12, int(w * k * (1 if a[:3] in ('Ves', 'Pan', 'Cap', 'Sac', 'Col') else small))) for a, w in p.items()}
FAR = {'Casque_0': 60, 'Gants_0': 14, 'Gants_1': 14, 'Capuche_0': 24, 'Sac_0': 60, 'Masque_0': 16, 'Pantalon_0': 120, 'Veste_0': 180, **two('Ski#_2', 24), 'Tige_r0_0': 24, 'Tige_l1_0': 24, **two('Baton#_0', 16)}
SEAT = {'Cagoule_0': 40, 'Casque_0': 130, 'Gants_0': 30, 'Gants_1': 30, 'Capuche_0': 60, 'Masque_0': 40, 'Pantalon_0': 260, 'Veste_0': 320, **two('Ski#_1', 50), **two('Ski#_2', 20), 'Chaussure_r0_0': 40, 'Chaussure_l1_0': 40, 'Tige_r0_0': 40, 'Tige_l1_0': 40}
def octa(N): N = N / np.abs(N).sum(1, keepdims=True); s = np.where(N[:, :2] >= 0, 1, -1); return np.where(N[:, 2:] < 0, (1 - np.abs(N[:, 1::-1])) * s, N[:, :2])
with open(OUT, 'wb') as f:
    f.write(np.uint32(3).tobytes())
    for pl, hair in ((plan(1.), True), (plan(.26, .8), True), (FAR, False)):
        Y, uv, c, s = build(pl, hair); n0 = Y.shape[2]
        key = np.concatenate([np.round(Y[0, 0], 5), np.round(Y[0, 1] * 14) / 14, np.round(uv, 4), s[:, None]], 1); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); Y, uv, c, s = Y[:, :, first], uv[first], c[first], s[first]; n = len(first)
        f2 = lambda *a: np.concatenate(a, 1).astype('<f2').tobytes(); z = np.zeros((n, 1)); print("foule", n0 // 3, "triangles", n, "sommets", "écart penché", np.abs(Y[1:3, 0] - Y[0, 0]).max().round(2))
        f.write(np.array([n, n0], '<u4').tobytes()); f.write(Y[0, 0].astype('<f4').tobytes()); f.write(Y[0, 1].astype('<f4').tobytes()); f.write(f2(Y[1, 0] - Y[0, 0], z)); f.write(f2(Y[2, 0] - Y[0, 0], z)); f.write(f2(octa(Y[1, 1]), octa(Y[2, 1]))); f.write(uv.astype('<f4').tobytes())
        f.write(np.concatenate([np.round(np.clip(c, 0, 1) ** (1 / 2.2) * 255), s[:, None]], 1).astype('u1').tobytes()); f.write(inv.astype('<i4').tobytes())
Y, uv, c, s = build(SEAT, False); P = Y[3, 0]; pz = PART['Pantalon_0'][0][3, 0]; hip = pz[pz[:, 2] < pz[:, 2].min() + .22]; drop = hip[:, 1].min(); rear = pz[:, 2].min(); shade = {JACKET, HOOD, PANTS}
c = np.where(np.isin(s, list(shade))[:, None], .45 + .75 * np.sqrt(c[:, :1]), c); c = c.reshape(-1, 3, 3).mean(1); s = s[::3]; s = np.where(s == HOOD, JACKET, s); c[s == LENS] = (.55, .22, .05); s = np.where(s == LENS, FIX, s)
Q = np.stack([P[:, 0], -(P[:, 2] - rear) + .20, P[:, 1] - drop - 2.325], 1); print("assis", len(P) // 3)
json.dump({"p": np.round(Q, 4).ravel().tolist(), "c": np.round(c, 3).tolist(), "s": s.tolist()}, open(SIT, 'w'), separators=(',', ':'))
