"""Étape 2 : tenue et matériel de ski modélisés sur mesure autour du corps (Blender 4.2).
Usage : python (avec bpy) make_outfit.py dossier_tissus corps.blend dossier_models/   -> human.glb (corps + tenue) et gear.glb (skis, chaussures, bâtons)
Repère Blender : Z haut, le skieur regarde vers -Y ; +X = sa gauche."""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, noise
from mathutils.kdtree import KDTree
src, outdir = sys.argv[-2], sys.argv[-1]      # avant eux : dossier des tissus simulés
bpy.ops.wm.open_mainfile(filepath=src)
human = bpy.data.objects["Human"]
rig = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
B = {b.name: (np.array(b.head_local), np.array(b.tail_local)) for b in rig.data.bones}
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))
pi = math.pi

def material(name, color, rough=0.5, metal=0.0, coat=0.0, tex=None):
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1); p.inputs["Roughness"].default_value = rough; p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat; p.inputs["Coat Roughness"].default_value = 0.08
    if tex:
        n = m.node_tree.nodes.new("ShaderNodeTexImage"); n.image = tex
        m.node_tree.links.new(n.outputs["Color"], p.inputs["Base Color"])
    return m

NOIR = material("noir", (0.018, 0.019, 0.022), 0.55)
MOUSSE = material("mousse", (0.03, 0.03, 0.033), 0.95)
COQUE = material("coque", (0.009, 0.0095, 0.012), 0.42, 0.0, 0.3)
ECRAN = material("ecran", (0.95, 0.34, 0.05), 0.07, 0.85)
SANGLE = material("sangle", (0.04, 0.042, 0.05), 0.85)
ROUGE = material("rouge", (0.030, 0.031, 0.036), 0.35, 0.0, 0.4)
PLAST = material("plastique", (0.035, 0.038, 0.045), 0.32, 0.0, 0.3)
GRIS = material("gris", (0.060, 0.062, 0.068), 0.4)
MAT_V = material("mat_v", (1, 1, 1), 0.45); METAL_V = material("metal_v", (1, 1, 1), 0.3, 0.9)
METAL = material("metal", (0.72, 0.73, 0.75), 0.28, 0.95)

def make(name, verts, faces, mats, midx=None, uvs=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, v)) for v in verts], [], faces); me.update()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    for m in (mats if isinstance(mats, (list, tuple)) else [mats]): me.materials.append(m)
    if midx is not None: me.polygons.foreach_set("material_index", list(midx))
    if uvs is not None:
        l = me.uv_layers.new(name="UVMap")
        for lp in me.loops: l.data[lp.index].uv = uvs[lp.vertex_index]
    return ob

def grid(name, f, nu, nv, mats, closed=False, cap=False, midx=None):
    """surface paramétrique f(u,v), u et v dans [0,1] ; closed : boucle en u ; cap : extrémités bouchées"""
    V = []; F = []; M = []
    cols = nu if closed else nu + 1
    for j in range(nv + 1):
        for i in range(cols): V.append(f(i / nu, j / nv))
    for j in range(nv):
        for i in range(nu):
            a = j * cols + i; b = j * cols + (i + 1) % cols
            F.append((a, b, b + cols, a + cols)); M.append(midx((i + .5) / nu, (j + .5) / nv) if midx else 0)
    if cap:
        F.append(tuple(range(cols))[::-1]); F.append(tuple(nv * cols + i for i in range(cols))); M += [0, 0]
    ob = make(name, V, F, mats, M)
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    return ob

def apply_mod(ob, kind, **kw):
    m = ob.modifiers.new("m", kind)
    for k, v in kw.items(): setattr(m, k, v)
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    while ob.modifiers.find(m.name) > 0: bpy.ops.object.modifier_move_up(modifier=m.name)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return ob

def shade(ob, deg=35):
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    if deg >= 180: bpy.ops.object.shade_smooth()
    else: bpy.ops.object.shade_smooth_by_angle(angle=math.radians(deg))
    return ob

def flat(ob):
    """facettes franches, comme le reste du monde"""
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob; bpy.ops.object.shade_flat(); return ob

def bake_materials(ob):
    """couleurs des matières reportées sur les sommets : une seule matière mate et une métallique (moins d'appels de dessin)"""
    me = ob.data; cols = []; slot = []
    for m in me.materials:
        p = m.node_tree.nodes["Principled BSDF"]; keep = m.name in ("ski_dessus", "ecran"); cols.append((1, 1, 1, 1) if keep else tuple(p.inputs["Base Color"].default_value))
        slot.append(m if keep else (METAL_V if p.inputs["Metallic"].default_value > .5 else MAT_V))
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER'); names = []; new = []
    for f in me.polygons:
        k = slot[f.material_index]
        if k.name not in names: names.append(k.name)
        new.append(names.index(k.name))
        for l in f.loop_indices: ca.data[l].color = cols[f.material_index]
    me.materials.clear(); [me.materials.append(bpy.data.materials[n]) for n in names]; me.polygons.foreach_set("material_index", new); me.color_attributes.active_color = ca

def join(name, obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1: bpy.ops.object.join()
    obs[0].name = name; obs[0].data.name = name
    return obs[0]

def box(name, c, s, mat, bev=0.004, rot=(0, 0, 0), taper=None):
    bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.name = name
    o.data.materials.append(mat)
    for v in o.data.vertices:
        k = 1.0 if taper is None or v.co.z < 0 else taper
        v.co = Vector((v.co.x * s[0] * k, v.co.y * s[1] * k, v.co.z * s[2]))
    o.location = c; o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    apply_mod(o, 'BEVEL', width=bev, segments=1)
    return shade(o, 50)

def coords(ob):
    P = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", P); return P.reshape(-1, 3)
def set_coords(ob, P):
    ob.data.vertices.foreach_set("co", P.ravel()); ob.data.update()
def normals(ob):
    ob.data.update(); N = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("normal", N); return N.reshape(-1, 3)

# ================================================================== vêtements : taillés dans le corps
def bisect(bm, co, no, sel=lambda f: True):
    """coupe nette ; retire le côté vers lequel pointe no"""
    fs = [f for f in bm.faces if sel(f.calc_center_median())]
    es = {e for f in fs for e in f.edges}; vs = {v for f in fs for v in f.verts}
    bmesh.ops.bisect_plane(bm, geom=fs + list(es) + list(vs), plane_co=co, plane_no=no, clear_outer=True, dist=1e-5)

WR = {s: B["hand_" + s][0] for s in "lr"}
FA = {s: (B["hand_" + s][0] - B["lowerarm_" + s][0]) / np.linalg.norm(B["hand_" + s][0] - B["lowerarm_" + s][0]) for s in "lr"}

def cut_copy(name, cuts):
    ob = human.copy(); ob.data = human.data.copy(); ob.name = name; bpy.context.collection.objects.link(ob)
    for m in list(ob.modifiers):
        if m.type != 'ARMATURE': ob.modifiers.remove(m)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    cuts(bm)
    # une seule nappe : on jette les îlots (bouche, langue…)
    seen = set(); isl = []
    for v in bm.verts:
        if v in seen: continue
        st = [v]; seen.add(v); comp = []
        while st:
            a = st.pop(); comp.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        isl.append(comp)
    big = max(len(c) for c in isl)
    bmesh.ops.delete(bm, geom=[v for c in isl if len(c) < big * 0.5 for v in c], context='VERTS')
    bm.to_mesh(ob.data); bm.free()
    ob.data.materials.clear()
    while ob.data.uv_layers: ob.data.uv_layers.remove(ob.data.uv_layers[0])
    return ob

def relax(ob, P, it, lam=0.6, mask=None):
    """lissage de Laplace ; les bords ne glissent que le long d'eux-mêmes"""
    E = np.empty(len(ob.data.edges) * 2, int); ob.data.edges.foreach_get("vertices", E); E = E.reshape(-1, 2)
    cnt = {}
    for p in ob.data.polygons:
        for k in p.edge_keys: cnt[k] = cnt.get(k, 0) + 1
    be = np.array([cnt.get((min(a, b), max(a, b)), 0) == 1 for a, b in E]); bv = np.zeros(len(P), bool); bv[E[be].ravel()] = True
    use = be | ~(bv[E[:, 0]] | bv[E[:, 1]])
    # un sommet intérieur voit aussi le bord ; un sommet de bord ne voit que le bord
    I = np.concatenate([E[:, 0], E[:, 1]]); J = np.concatenate([E[:, 1], E[:, 0]]); bb = np.concatenate([be, be])
    ok = ~bv[I] | bb; I, J = I[ok], J[ok]
    n = np.bincount(I, minlength=len(P)).astype(float); n[n == 0] = 1
    m = np.ones(len(P)) if mask is None else mask
    for _ in range(it):
        A = np.stack([np.bincount(I, P[J, k], len(P)) for k in range(3)], 1) / n[:, None]
        P = P + (A - P) * (lam * m)[:, None]
    return P

def smooth_weights(ob, it):
    """répartition des os adoucie : le tissu suit sans casser"""
    names = [g.name for g in ob.vertex_groups]; W = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for g in v.groups: W[v.index, g.group] = g.weight
    keep = [i for i, n in enumerate(names) if n in B]
    W = W[:, keep]; W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    E = np.empty(len(ob.data.edges) * 2, int); ob.data.edges.foreach_get("vertices", E); E = E.reshape(-1, 2)
    I = np.concatenate([E[:, 0], E[:, 1]]); J = np.concatenate([E[:, 1], E[:, 0]]); n = np.maximum(np.bincount(I, minlength=len(W)), 1)
    for _ in range(it):
        W = W * 0.5 + 0.5 * np.stack([np.bincount(I, W[J, k], len(W)) for k in range(W.shape[1])], 1) / n[:, None]
    set_weights(ob, W, [names[i] for i in keep])

def set_weights(ob, W, names):
    ob.vertex_groups.clear()
    idx = np.argsort(-W, 1)[:, :4]
    T = np.take_along_axis(W, idx, 1); T /= np.maximum(T.sum(1, keepdims=True), 1e-9)
    gs = [ob.vertex_groups.new(name=n) for n in names]
    for v in range(len(W)):
        for k in range(4):
            if T[v, k] > 0.004: gs[idx[v, k]].add([v], float(T[v, k]), 'REPLACE')

def attach(ob, bone=None):
    if bone:
        ob.vertex_groups.clear(); g = ob.vertex_groups.new(name=bone); g.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
    ob.parent = rig
    if not any(m.type == 'ARMATURE' for m in ob.modifiers): ob.modifiers.new("Armature", 'ARMATURE').object = rig

def weights_from(ob, ref):
    """poids copiés de la surface de référence la plus proche"""
    names = [g.name for g in ref.vertex_groups if g.name in B]; ix = {ref.vertex_groups[n].index: k for k, n in enumerate(names)}
    R = np.zeros((len(ref.data.vertices), len(names)))
    for v in ref.data.vertices:
        for g in v.groups:
            if g.group in ix: R[v.index, ix[g.group]] = g.weight
    kd = KDTree(len(ref.data.vertices))
    for v in ref.data.vertices: kd.insert(v.co, v.index)
    kd.balance(); W = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for co, i, d in kd.find_n(v.co, 8): W[v.index] += R[i] / (d + 0.004)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9); set_weights(ob, W, names)

def finish_cloth(ob, uv0, uv1, cav):
    """UV0 : distances aux motifs (en mètres), UV1 : trame du tissu, couleur : creux des coutures"""
    for nm, A in (("UVMap", uv0), ("UV2", uv1)):
        l = ob.data.uv_layers.new(name=nm)
        L = np.empty(len(ob.data.loops), int); ob.data.loops.foreach_get("vertex_index", L)
        l.data.foreach_set("uv", A[L].ravel())
    ca = ob.data.color_attributes.new("creux", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", np.stack([cav, cav, cav, np.ones_like(cav)], 1).ravel()); ob.data.color_attributes.active_color = ca
    ob.data.materials.append(bpy.data.materials.new(ob.name + "_mat")); shade(ob, 180)

def nz(P, s, seed=0.0): return np.array([noise.noise(Vector((p[0] * s[0] + seed, p[1] * s[1], p[2] * s[2]))) for p in P])

def arm_coord(P):
    """abscisse le long du bras (0 à l'épaule) et appartenance à la manche"""
    s = np.where(P[:, 0] > 0, 1.0, -1.0)[:, None]; Q = P * np.concatenate([s, np.ones_like(s), np.ones_like(s)], 1)
    a, b, c = B["upperarm_l"][0], B["lowerarm_l"][0], B["hand_l"][0]
    def seg(p, q):
        d = q - p; L = np.linalg.norm(d); t = np.clip(((Q - p) @ d) / L ** 2, -0.3, 1.2); return t * L, np.linalg.norm(Q - p - t[:, None] * d, axis=1), L
    t1, d1, L1 = seg(a, b); t2, d2, L2 = seg(b, c)
    return np.where(d1 < d2, t1, L1 + t2), L1 + L2

# --- veste, pantalon et capuche : tissu simulé par tools/make_tenue.py, monté ici
TN = sys.argv[-3] + "/"
J_ = __import__("json").load(open(TN + "pose.json")); BN = J_["names"]; M8 = np.array(J_["steps"][8]).reshape(-1, 3, 4)
g2 = lambda P: np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1); b2 = lambda P: np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)
def top4(W): i = np.argsort(-W, 1)[:, 4:]; W = W.copy(); np.put_along_axis(W, i, 0, 1); return W / W.sum(1, keepdims=True)
def monte(nm, uv, tex, lip=.006, sub=1, bulge=None, sharp=()):
    z = np.load(TN + nm + ".npz"); F = [[int(i) for i in f if i >= 0] for f in z["F"]]; Q, P0, W = z["Q"], z["P0"], z["W"]
    o = make(nm.split("_")[0].capitalize(), Q, F, [])
    E = np.array([e.vertices[:] for e in o.data.edges]); cnt = {}
    for p in o.data.polygons:
        for k in p.edge_keys: cnt[k] = cnt.get(k, 0) + 1
    be = np.array([e for e in E if cnt[tuple(sorted(e))] == 1]); nb = {}
    for a, b in be: nb.setdefault(a, []).append(b); nb.setdefault(b, []).append(a)
    ids = np.array(list(nb)); 
    for _ in range(6): Q[ids] = .5 * Q[ids] + .5 * np.array([Q[nb[i]].mean(0) for i in ids])      # ourlets lissés
    set_coords(o, Q); set_weights(o, W, BN)
    at = o.data.attributes.new("patron", 'FLOAT_VECTOR', 'POINT'); at.data.foreach_set("vector", P0.astype(np.float32).ravel())
    if lip: apply_mod(o, 'SOLIDIFY', thickness=lip, offset=-1, use_rim=True, use_rim_only=True)
    if sub: apply_mod(o, 'SUBSURF', levels=sub, render_levels=sub)
    n = len(o.data.vertices); P0 = np.empty(n * 3); o.data.attributes["patron"].data.foreach_get("vector", P0); P0 = P0.reshape(-1, 3); Q = coords(o)
    if bulge: Q = Q + normals(o) * bulge(P0)[:, None]; set_coords(o, Q)
    W = np.zeros((n, len(BN))); gi = {g.index: BN.index(g.name) for g in o.vertex_groups}
    for v in o.data.vertices:
        for g in v.groups: W[v.index, gi[g.group]] = g.weight
    W = top4(W); set_weights(o, W, BN); Nq = normals(o); bpy.data.objects.remove(o.copy()) 
    # retour à la pose de repos : le squelette du jeu remet le tissu exactement dans ses plis
    M = np.einsum('vb,bij->vij', W, M8); R = b2(np.linalg.solve(M[:, :, :3], (g2(Q) - M[:, :, 3])[:, :, None])[:, :, 0]); Nr = b2(np.linalg.solve(M[:, :, :3], g2(Nq)[:, :, None])[:, :, 0]); Nr /= np.linalg.norm(Nr, axis=1)[:, None]
    set_coords(o, R); L = np.empty(len(o.data.loops), int); o.data.loops.foreach_get("vertex_index", L); uvs = np.zeros((len(L), 2))
    for p in o.data.polygons:
        li = list(p.loop_indices); vi = L[li]; uvs[li] = uv(P0[vi])
    l = o.data.uv_layers.new(name="UVMap"); l.data.foreach_set("uv", uvs.ravel())
    TENUE.append((o, Q, Nq)); o["n"] = 0; o.data.materials.append(bpy.data.materials.new(tex)); [setattr(p, "use_smooth", True) for p in o.data.polygons]
    o.data.normals_split_custom_set_from_vertices([tuple(k) for k in Nr]); attach(o); return o
TENUE = []
def wrap(u): u = u.copy(); return u - np.round(u - u[0]) if np.ptp(u) > .5 else u
def uv_veste(P):
    ax = np.abs(P[:, 0]); d = (ax - 0.205) * 0.88 + (1.47 - P[:, 2]) * 0.18; d = np.where(P[:, 2] < 1.20, np.where(ax > 0.30, .1, -.1), d)
    if d.mean() > 0:
        ac, AL = arm_coord(P); s = np.sign(P[:, 0].mean()); Q = P * [s, 1, 1]; a, b, c = B["upperarm_l"][0], B["lowerarm_l"][0], B["hand_l"][0]; k = ac.mean() > np.linalg.norm(b - a); p0, dr = (b, c - b) if k else (a, b - a); dr = dr / np.linalg.norm(dr)
        e1 = np.array([.35, .5, 1.]); e1 -= dr * (e1 @ dr); e1 /= np.linalg.norm(e1); e2 = np.cross(dr, e1); q = Q - p0; return np.stack([wrap(np.arctan2(q @ e2, q @ e1) / (2 * pi)) + .5, np.clip(ac * .645 / AL + .0, .002, .655) / .66 * .5], 1)
    A = np.arctan2(P[:, 0], -P[:, 1] - .0); r = np.hypot(P[:, 0], P[:, 1]); z = P[:, 2] + np.where(P[:, 2] > 1.42, .75 * np.maximum(0, .20 - r), 0); return np.stack([wrap(A / (2 * pi)) + .5, .5 + np.clip((z - .78) / .96, .001, .999) * .5], 1)
def uv_pant(P):
    s = 1 if P[:, 0].mean() > 0 else -1; x = P[:, 0] * s; lc = 0.115 + (0.206 - 0.115) * np.clip((1.014 - P[:, 2]) / 0.94, 0, 1); return np.stack([wrap(np.arctan2(x - lc, -P[:, 1] - .0) / (2 * pi)) + .5, np.clip((P[:, 2] - .08) / 1.0, .001, .999)], 1)
def poches(P):
    s = np.sign(P[:, 0]); x = P[:, 0] * s; lc = 0.115 + (0.206 - 0.115) * np.clip((1.014 - P[:, 2]) / 0.94, 0, 1); X = np.arctan2(x - lc, -P[:, 1]) / (2 * pi) * .70; return .010 * smooth(.080, .058, np.abs(X - .195)) * smooth(.092, .070, np.abs(P[:, 2] - .755))
monte("veste_c", uv_veste, "tenue_veste"); monte("pantalon_b", uv_pant, "tenue_pantalon", bulge=poches)
monte("capuche", lambda P: np.stack([P[:, 0] / 1.26 + .25, P[:, 1] * .4 + P[:, 2] * .4 + .05], 1) * [1, 0] + np.stack([P[:, 0] * 0, .88 + P[:, 1] * .02], 1), "tenue_capuche", lip=.008, sub=1)
monte("capuchesac", lambda P: np.stack([P[:, 0] / 1.26 + .25, P[:, 1] * 0 + .88 + P[:, 1] * .02], 1), "tenue_capuche", lip=.008, sub=1)
# sac à dos (tools/tenue/sac.py) : la matière de chaque morceau voyage dans la composante verte de la couleur
z = np.load(TN + "sac.npz"); F = [[int(i) for i in f if i >= 0] for f in z["F"]]; Q, P0 = z["Q"], z["P"]; W = top4(z["W"]); sac = make("Sac", Q, F, [bpy.data.materials.new("sac")]); sac["mat"] = 1; shade(sac, 50); Nq = normals(sac)
SACM = np.zeros(len(Q)); [SACM.__setitem__(f, m) for f, m in zip(F, z["M"])]; Nc = np.empty(len(sac.data.loops) * 3); sac.data.corner_normals.foreach_get("vector", Nc); Nc = Nc.reshape(-1, 3); L = np.empty(len(sac.data.loops), int); sac.data.loops.foreach_get("vertex_index", L)
M = np.einsum('vb,bij->vij', W, M8); R = b2(np.linalg.solve(M[:, :, :3], (g2(Q) - M[:, :, 3])[:, :, None])[:, :, 0]); Nr = b2(np.linalg.solve(M[L][:, :, :3], g2(Nc)[:, :, None])[:, :, 0]); Nr /= np.linalg.norm(Nr, axis=1)[:, None]
uvs = np.zeros((len(L), 2))
for p in sac.data.polygons:
    li = list(p.loop_indices); n = np.abs(np.cross(P0[L[li[1]]] - P0[L[li[0]]], P0[L[li[2]]] - P0[L[li[0]]])); k = int(n.argmax()); uvs[li] = P0[L[li]][:, [[1, 2], [0, 2], [0, 1]][k]]
sac.data.uv_layers.new(name="UVMap").data.foreach_set("uv", uvs.ravel()); set_coords(sac, R); set_weights(sac, W, BN); sac.data.normals_split_custom_set([tuple(k) for k in Nr]); attach(sac); TENUE.append((sac, Q, Nq))

g_parts = []
for s, sg in (("l", 1), ("r", -1)):
    gl = cut_copy("Gant_" + s, lambda bm: bisect(bm, WR[s] - FA[s] * 0.06, -FA[s], lambda c: True) or
                  bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().x * sg < 0.42], context='FACES'))
    P = coords(gl); P = relax(gl, P, 3); set_coords(gl, P); N = normals(gl)
    t = (P - WR[s]) @ FA[s]
    P = P + N * (0.0105 + 0.0185 * smooth(0.0, -0.045, t))[:, None]; set_coords(gl, relax(gl, P, 1)); smooth_weights(gl, 1)
    P = coords(gl); N = normals(gl); t = (P - WR[s]) @ FA[s]
    cuff = np.minimum(np.abs(t + 0.012), 0.02)                              # serrage au poignet
    P = P - N * (0.005 * smooth(0.010, 0.0, np.abs(t + 0.008)))[:, None]; set_coords(gl, P)
    finish_cloth(gl, np.stack([-t - 0.040, 1 - t], 1), P[:, [0, 2]], 0.6 + 0.4 * smooth(0.0, 0.01, np.abs(t + 0.008)))
    g_parts.append(gl)
gg = join("Gants", g_parts); apply_mod(gg, "SUBSURF", levels=1, render_levels=1); shade(gg, 180)

# tour de cou : gaine lisse autour du cou et du bas du visage
HP = coords(human); HP = HP[(np.abs(HP[:, 0]) < 0.12) & (HP[:, 2] > 1.5) & (HP[:, 2] < 1.79)]
cy = lambda z: -0.045 - 0.035 * float(smooth(1.60, 1.69, z))
NZ, NA = 22, 64
Rm = np.zeros((NZ + 1, NA))
for j in range(NZ + 1):
    for i in range(NA):
        a = 2 * pi * i / NA; z = 1.575 + 0.155 * j / NZ
        z += 0.012 * (j / NZ) * (-math.cos(a)) * 0.6
        Q = HP[np.abs(HP[:, 2] - z) < 0.016]; d = np.array([math.sin(a), -math.cos(a)])
        r = (Q[:, 0] * d[0] + (Q[:, 1] - cy(z)) * d[1]); perp = np.abs(Q[:, 0] * d[1] - (Q[:, 1] - cy(z)) * d[0])
        rr = r[(perp < 0.016) & (r > 0)]; Rm[j, i] = min(rr.max() if len(rr) else 0.07, 0.112)
for _ in range(10):
    Rm = 0.5 * Rm + 0.25 * (np.roll(Rm, 1, 1) + np.roll(Rm, -1, 1)); X = np.pad(Rm, ((1, 1), (0, 0)), 'edge'); Rm = 0.5 * Rm + 0.25 * (X[:-2] + X[2:])
def buff(u, w):
    i = int(round(u * NA)) % NA; j = int(round(w * NZ)); a = 2 * pi * u; z = 1.575 + 0.155 * w + 0.0072 * w * -math.cos(a)
    fold = 0.0022 * math.sin(w * 26 + 1.6 * math.sin(a * 2)) * (1 - w * 0.6)
    r = Rm[j, i] + 0.009 - 0.020 * float(smooth(0.30, 0.05, w)) + fold - (0.004 if j == NZ else 0)
    return (r * math.sin(a), cy(z) - r * math.cos(a), z)
b = grid("Cagoule", buff, NA, NZ, SANGLE, closed=True); shade(b, 180)
weights_from(b, human)

# col montant : deux épaisseurs, ouvert en V sous le menton
def col(u, w):
    i = u * NA; k = int(i) % NA; f = i - int(i); a = 2 * pi * u; j = min(NZ, int(round((.10 + .50 * min(w, 1)) * NZ))); fr = float(smooth(-.80, -1.0, -math.cos(a) * -1)) if 0 else float(smooth(.90, 1.0, math.cos(a)))
    rr = (Rm[j, k] * (1 - f) + Rm[j, (k + 1) % NA] * f); e = .034 + .010 * math.sin(pi * w) + .003 * math.sin(3 * a + 1.3) * w - .012 * w
    z = 1.560 + w * (.098 - .020 * fr) + .010 * w * -math.cos(a) * -1; r_ = rr + e
    return (r_ * math.sin(a), cy(1.60) - r_ * math.cos(a), z)
co = grid("Col", col, 72, 8, [], closed=True); weights_from(co, human); apply_mod(co, 'SOLIDIFY', thickness=.011, offset=-1); apply_mod(co, 'SUBSURF', levels=1, render_levels=1)
P = coords(co); Q8 = P; L = np.empty(len(co.data.loops), int); co.data.loops.foreach_get("vertex_index", L); uvs = np.zeros((len(L), 2))
for p in co.data.polygons: li = list(p.loop_indices); V_ = P[L[li]]; A = np.arctan2(V_[:, 0], -(V_[:, 1] - cy(1.60))); uvs[li] = np.stack([wrap(A / (2 * pi)) + .5, .5 + (V_[:, 2] + .02 - .78) / .96 * .5], 1)
co.data.uv_layers.new(name="UVMap").data.foreach_set("uv", uvs.ravel()); co.data.materials.append(bpy.data.materials.new("tenue_col")); [setattr(p, "use_smooth", True) for p in co.data.polygons]; attach(co)
W_ = np.zeros((len(P), len(BN))); gi = {g.index: BN.index(g.name) for g in co.vertex_groups}
for v_ in co.data.vertices:
    for g in v_.groups: W_[v_.index, gi[g.group]] = g.weight
M_ = np.einsum('vb,bij->vij', W_, M8); Q8 = b2(np.einsum('vij,vj->vi', M_, np.c_[g2(P), np.ones(len(P))])); N8 = b2(np.einsum('vij,vj->vi', M_[:, :, :3], g2(normals(co)))); TENUE.append((co, Q8, N8 / np.linalg.norm(N8, axis=1)[:, None]))

# ================================================================== casque et masque (repère du corps, liés à la tête)
C = np.array([0.0, -0.058, 1.768]); RX, RY, RZ = 0.119, 0.141, 0.130
def shell(a, z, e=0.0):
    """point de la coque : a = azimut (0 = devant), z = altitude"""
    h = (z - C[2]) / RZ; k = max(0.0, 1 - abs(h) ** (2.15 if h > 0 else 3.4)) ** (1 / 2.15)
    n = 2.25; c, s = math.cos(a), math.sin(a); r = (abs(s / RX) ** n + abs(c / RY) ** n) ** (-1 / n)
    r = r * k + e; return np.array([r * s, C[1] - r * c, z])
def rim(a):
    d = abs((a + pi) % (2 * pi) - pi); return 1.803 - 0.108 * float(smooth(0.98, 1.42, d)) - 0.004 * float(smooth(1.9, 3.1, d))
def dome(u, w, e=0.0):
    a = 2 * pi * u; th = w * pi / 2; zt = C[2] + RZ
    # rangées serrées près du sommet, puis descente jusqu'au bord
    z = zt - (zt - rim(a)) * (1 - math.cos(th)); d = abs((a + pi) % (2 * pi) - pi)
    q = shell(a, min(z, zt - 1e-5), e + 0.006 * float(smooth(0.8, 1.0, w)) * float(smooth(1.0, 0.5, d)))
    if w == 0: q = np.array([0, C[1], zt + e])
    else: q[2] += e * math.cos(th)
    return q
h = grid("Coque", dome, 56, 18, [COQUE, NOIR], closed=True)
bm = bmesh.new(); bm.from_mesh(h.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(h.data); bm.free()
apply_mod(h, 'SOLIDIFY', thickness=0.013, offset=-1, material_offset_rim=1, material_offset=1, use_even_offset=False)
# aérations : fentes découpées dans la coque
cutters = []
for sx in (-1, 1):
    for x, y, L, tilt in ((0.024, -0.115, 0.050, 0.02), (0.056, -0.085, 0.062, 0.10), (0.024, -0.035, 0.050, 0.0), (0.060, -0.005, 0.055, -0.08), (0.028, 0.040, 0.045, -0.04)):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8); c = bpy.context.object
        for vv in c.data.vertices: vv.co = Vector((vv.co.x * 0.0072, vv.co.y * L / 2, vv.co.z * 0.10))
        c.location = (sx * x, y, C[2] + RZ * 0.93); c.rotation_euler = (0, 0, sx * tilt); cutters.append(c)
cut = join("coupe", cutters); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); cut.data.materials.clear(); cut.data.materials.append(NOIR)
apply_mod(h, 'BOOLEAN', object=cut, operation='DIFFERENCE', solver='EXACT'); bpy.data.objects.remove(cut)
shade(h, 32)
inner = grid("Calotte", lambda u, w: dome(u, w, -0.020), 32, 10, MOUSSE, closed=True); shade(inner, 180)
# liseré du bord et bande décorative
def tube(name, path, r, mat, n=8, closed=True):
    Pt = np.array(path); m = len(Pt)
    T = np.roll(Pt, -1, 0) - np.roll(Pt, 1, 0) if closed else np.gradient(Pt, axis=0)
    T /= np.linalg.norm(T, axis=1)[:, None]; up = np.array([0, 0, 1.0]); A = np.cross(T, up); bad = np.linalg.norm(A, axis=1) < 1e-3; A[bad] = [1, 0, 0]
    A /= np.linalg.norm(A, axis=1)[:, None]; Bn = np.cross(T, A)
    rr = r if isinstance(r, tuple) else (r, r)
    V = [Pt[i] + A[i] * rr[0] * math.cos(2 * pi * k / n) + Bn[i] * rr[1] * math.sin(2 * pi * k / n) for i in range(m) for k in range(n)]
    F = [(i * n + k, i * n + (k + 1) % n, ((i + 1) % m) * n + (k + 1) % n, ((i + 1) % m) * n + k) for i in range(m if closed else m - 1) for k in range(n)]
    if not closed: F += [tuple(range(n)), tuple((m - 1) * n + k for k in range(n))[::-1]]
    o = make(name, V, F, mat); bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    return shade(o, 180)
trim = tube("Lisere", [dome(i / 56, 1.0, -0.005) for i in range(56)], (0.0085, 0.0055), NOIR)
stripes = [grid("Bande", lambda u, w, sx=sx: shell(sx * (0.62 + 2.1 * u), 1.812 + 0.012 * math.sin(u * pi) + (w - 0.5) * 0.010 * math.sin(pi * min(1, u * 1.15 + 0.02)) , 0.0008), 40, 1, ROUGE) for sx in (-1, 1)]
[shade(s, 180) for s in stripes]
casque = join("Casque", [h, inner, trim] + stripes)

# masque : cadre galbé, écran bombé, mousse et sangle passant sur le casque
GZ, GH, GA = 1.759, 0.0415, 1.02
def gsurf(a, z, e=0.0):
    r = 1 / math.sqrt((math.sin(a) / 0.108) ** 2 + (math.cos(a) / 0.140) ** 2) + e
    return np.array([r * math.sin(a), -0.055 - r * math.cos(a), z])
def outline(t, k=1.0):
    c, s = math.cos(t), math.sin(t); n = 2 / 3.0
    a = GA * k * math.copysign(abs(c) ** n, c); z = GH * k * math.copysign(abs(s) ** n, s)
    if s < 0: z += 0.020 * k * math.exp(-(a / 0.17) ** 2) * abs(s) ** n      # passage du nez
    return a, GZ + z * (1 - 0.12 * abs(a) / GA)
def ring(prof, name, mat, n=56):
    return grid(name, lambda u, w: gsurf(*outline(2 * pi * u, prof(w)[0]), prof(w)[1]), n, 8, mat, closed=True)
frame = ring(lambda w: (0.955 + 0.075 * math.cos(2 * pi * w) * -1 + 0.02, 0.004 + 0.008 * math.sin(2 * pi * w)), "Cadre", PLAST); shade(frame, 180)
foam = grid("Mousse", lambda u, w: gsurf(*outline(2 * pi * u, 1.0 - 0.03 * w), 0.002 - 0.030 * w), 56, 2, MOUSSE, closed=True); shade(foam, 180)
def lens(u, w):
    k = w * 0.95; a, z = outline(2 * pi * u, max(k, 1e-4)); return gsurf(a, z, 0.006 + 0.007 * (1 - k ** 2.4))
ecran = grid("Verre", lens, 56, 8, ECRAN, closed=True); shade(ecran, 180)
def strap(u, w):
    a = 0.93 + u * (2 * pi - 1.86); d = min(a, 2 * pi - a); k = float(smooth(0.98, 1.32, d)); z = GZ + 0.012 * float(smooth(1.2, 3.0, d)) + (w - 0.5) * 0.036
    p0, p1 = gsurf(a, z, 0.002), shell(a, z, 0.0035); return p0 * (1 - k) + p1 * k
sangle = grid("Sangle", strap, 48, 2, SANGLE); apply_mod(sangle, 'SOLIDIFY', thickness=0.0025, offset=1); shade(sangle, 40)
masque = join("Masque", [frame, foam, ecran, sangle])
for o in (casque, masque): bake_materials(o); attach(o, "head")
bake_materials(b)
attach(b)

# visage : tête et cou seulement ; cheveux sous le casque
bpy.data.objects.remove(human)
# ombre des creux : ciel visible depuis chaque sommet, tenue complète en position de descente
from mathutils.bvhtree import BVHTree
BV = []
for skip in (("Sac", "Capuchesac"), ("Capuche",)):      # sans sac, puis avec
    V = []; F = []
    for o, Q, Nq in TENUE:
        if o.name not in skip: k = len(V); V += [Vector(q) for q in Q]; F += [[i + k for i in p.vertices] for p in o.data.polygons]
    BV.append(BVHTree.FromPolygons(V, F))
rg = np.random.default_rng(1); D = rg.normal(size=(40, 3)); D /= np.linalg.norm(D, axis=1)[:, None]
for o, Q, Nq in TENUE:
    ao = np.zeros(len(Q)); bv = BV[o.name in ("Sac", "Capuchesac")]
    for i in range(len(Q)):
        n = Nq[i]; d = D * np.where(D @ n < 0, -1, 1)[:, None]; p = Vector(Q[i] + n * .004); w = d @ n; ao[i] = sum(w[k] for k in range(40) if bv.ray_cast(p, Vector(d[k]), .35)[0] is None) / w.sum()
    E = np.empty(len(o.data.edges) * 2, int); o.data.edges.foreach_get("vertices", E); E = E.reshape(-1, 2); I = np.r_[E[:, 0], E[:, 1]]; K = np.r_[E[:, 1], E[:, 0]]
    for _ in range(2): ao = .5 * ao + .5 * np.bincount(I, ao[K], len(ao)) / np.maximum(np.bincount(I, minlength=len(ao)), 1)
    ca = o.data.color_attributes.new("creux", 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set("color", np.stack([ao, SACM / 3 if o.name == "Sac" else ao, ao, ao * 0 + 1], 1).ravel()); o.data.color_attributes.active_color = ca; (o.data.attributes.remove(o.data.attributes["patron"]) if "patron" in o.data.attributes else None); print("AO", o.name, ao.min().round(2), ao.mean().round(2))

GLB = dict(export_format='GLB', use_selection=True, export_apply=True, export_normals=True, export_yup=True, export_animations=False, export_morph=False,
           export_vertex_color='ACTIVE', export_image_format='JPEG', export_jpeg_quality=88)
body = [o for o in bpy.data.objects]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(outdir, "human.glb"), export_skins=True, **GLB)
for o in body: print("OBJ", o.name, len(o.data.vertices) if o.type == 'MESH' else o.type)

# ================================================================== matériel : skis, chaussures, bâtons
gear = []
def se(a, n): c, s = math.cos(a), math.sin(a); return math.copysign(abs(c) ** (2 / n), c), math.copysign(abs(s) ** (2 / n), s)
# --- ski de 1,72 m : ligne de cote, spatule et talon relevés, dessus imprimé, carres en acier
W, Hh = 128, 2048
yy, xx = np.mgrid[0:Hh, 0:W]; u = xx / W; t = yy / Hh
im = np.zeros((Hh, W, 4)); im[..., 3] = 1; im[..., :3] = (0.011, 0.0115, 0.013)
hh = sum(a * np.sin(xx / W * p + q) * np.sin(t * s + c) for a, p, q, s, c in ((1, 2.1, .3, 9, 0), (.6, 4.2, 1, 21, 2), (.4, 6.5, 4, 37, 1), (1.2, .8, 0, 5, 3))); iso = np.abs(np.mod(hh * 5, 1) - .5) < .045; im[iso, :3] = (0.050, 0.052, 0.058)
for y0, hgt in ((.80, .10), (.74, .07), (.16, .06)): m = (t > y0) & (t < y0 + hgt * (1 - np.abs(u - .5) * 1.7) ); im[m, :3] = (0.028, 0.029, 0.033)
im[(u < 0.05) | (u > 0.95), :3] = (0.02, 0.02, 0.025)
try:
    from PIL import Image, ImageDraw, ImageFont
    fp = next(p for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-BoldOblique.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf") if os.path.exists(p))
    tx = Image.new("L", (520, W), 0); ImageDraw.Draw(tx).text((10, 14), "ARC 1600", font=ImageFont.truetype(fp, 88), fill=255)
    A = np.rot90(np.array(tx) / 255.0, 1); y0 = int(0.10 * Hh); y0 = int(0.385 * Hh) - 260
    im[int(0.13 * Hh):int(0.13 * Hh) + 520, :, :3] = im[int(0.13 * Hh):int(0.13 * Hh) + 520, :, :3] * (1 - A[..., None]) + 0.30 * A[..., None]
except Exception as e: print("TEXTE", e)
img = bpy.data.images.new("ski_dessus", W, Hh); img.colorspace_settings.name = 'sRGB'
srgb = np.where(im[..., :3] < 0.0031308, im[..., :3] * 12.92, 1.055 * np.power(np.maximum(im[..., :3], 1e-6), 1 / 2.4) - 0.055); im[..., :3] = srgb
img.pixels.foreach_set(im.astype(np.float32).ravel()); img.pack()
DESSUS = material("ski_dessus", (1, 1, 1), 0.22, 0.0, 0.7, img)
SEMELLE = material("semelle", (0.02, 0.02, 0.024), 0.4)
L = 1.72; NS = 44
V, F, M, UV = [], [], [], []
for j in range(NS + 1):
    k = j / NS; y = 0.80 - L * k                                             # talon (+Y) vers spatule (-Y)
    s = 2 * k - 1; hw = 0.0355 + 0.0215 * (abs(s) ** 2.0) + (0.004 if s > 0 else 0) * s
    end = min(k * L, (1 - k) * L); rnd = 0.095 if s > 0 else 0.03
    if end < rnd: hw *= max(0.06, math.sqrt(max(0.0, 1 - ((rnd - end) / rnd) ** 2.4)))
    rise = 0.0
    if k > 0.86: q = (k - 0.86) / 0.14; rise = 0.105 * q ** 2.1
    if k < 0.05: q = (0.05 - k) / 0.05; rise = 0.012 * q ** 2
    th = 0.005 + 0.011 * max(0.0, 1 - abs(s) ** 2.2)
    b0 = rise; e = 0.0022
    prof = [(-hw, b0), (-hw, b0 + e), (-hw * 0.985, b0 + th * 0.8), (-hw * 0.93, b0 + th), (hw * 0.93, b0 + th), (hw * 0.985, b0 + th * 0.8), (hw, b0 + e), (hw, b0)]
    for (x, z) in prof: V.append((x, y, z)); UV.append((x / (2 * max(hw, 1e-4)) + 0.5, k))
for j in range(NS):
    for i in range(8):
        a = j * 8 + i; bb = j * 8 + (i + 1) % 8; F.append((a, bb, bb + 8, a + 8)); M.append([1, 2, 0, 0, 0, 2, 1, 2][i])
F += [tuple(range(8)), tuple(NS * 8 + i for i in range(8))]; M += [2, 2]
ski = make("Ski", V, F, [DESSUS, METAL, SEMELLE], M, UV)
bm = bmesh.new(); bm.from_mesh(ski.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(ski.data); bm.free(); shade(ski, 28)
# fixation : plaque, butée avant, talonnière
parts = [ski, box("plaque", (0, -0.02, 0.0215), (0.062, 0.46, 0.012), NOIR, 0.003),
    box("butee", (0, -0.215, 0.043), (0.064, 0.075, 0.034), PLAST, 0.008, taper=0.78), box("aile1", (0.030, -0.178, 0.056), (0.018, 0.052, 0.022), ROUGE, 0.006, (0, 0, 0.35)),
    box("aile2", (-0.030, -0.178, 0.056), (0.018, 0.052, 0.022), ROUGE, 0.006, (0, 0, -0.35)), box("capot", (0, -0.222, 0.064), (0.034, 0.05, 0.012), METAL, 0.004),
    box("talon1", (0, 0.205, 0.050), (0.058, 0.080, 0.046), PLAST, 0.010, taper=0.8), box("talon2", (0, 0.178, 0.078), (0.050, 0.036, 0.020), ROUGE, 0.006, (0.3, 0, 0)),
    box("levier", (0, 0.245, 0.086), (0.030, 0.075, 0.010), PLAST, 0.004, (0.55, 0, 0)), box("frein1", (0.050, 0.10, 0.030), (0.006, 0.16, 0.006), METAL, 0.002, (0.10, 0, 0)), box("frein2", (-0.050, 0.10, 0.030), (0.006, 0.16, 0.006), METAL, 0.002, (0.10, 0, 0)),
    box("fr1", (0.050, 0.175, 0.040), (0.012, 0.045, 0.014), NOIR, 0.003, (0.2, 0, 0)), box("fr2", (-0.050, 0.175, 0.040), (0.012, 0.045, 0.014), NOIR, 0.003, (0.2, 0, 0))]
gear.append(join("Ski", parts))
# --- chaussure : bas de coque par sections talon -> pointe, collier pivotant à la cheville
def interp(x, xs, ys):
    return float(np.interp(x, xs, ys))
def bas(u, w, e=0.0):
    k = w; y = 0.148 - 0.325 * k; a = 2 * pi * u
    hw = interp(k, [0, .04, .12, .3, .5, .72, .88, .96, 1], [.012, .030, .040, .043, .046, .052, .047, .034, .012])
    top = interp(k, [0, .05, .15, .3, .42, .55, .7, .85, .95, 1], [.125, .180, .205, .212, .200, .165, .132, .115, .100, .080])
    bot = interp(k, [0, .05, .9, 1], [.066, .052, .052, .066])
    c, s = se(a, 2.9); z = (top + bot) / 2 + (top - bot) / 2 * s; tp = 1 - 0.20 * max(0, s) ** 1.5
    n = np.array([c, 0, s]); return np.array([hw * tp * c, y, z]) + n * e
CY, CZ = 0.045, 0.173                                                       # pivot de cheville (repère du ski)
def tige(u, w, e=0.0):
    a = 2 * pi * u; s, c = math.sin(a), math.cos(a); z = -0.045 + w * (0.215 + 0.03 * (-c if c < 0 else 0) + 0.0)
    rx = interp(w, [0, .25, .6, 1], [.049, .051, .057, .064]) + e; ry = interp(w, [0, .25, .6, 1], [.072, .066, .069, .076]) + e
    return np.array([rx * s, 0.012 - ry * c, z])
for s, sg in (("l", 1), ("r", -1)):
    sh = grid("bas", bas, 24, 26, PLAST, closed=True, cap=True); shade(sh, 32)
    ps = [sh, box("sem1", (0, 0.105, 0.046), (0.062, 0.085, 0.020), NOIR, 0.004), box("sem2", (0, -0.125, 0.046), (0.070, 0.105, 0.020), NOIR, 0.004)]
    # nervure latérale et boucles du cou-de-pied
    for kk, hgt in ((0.52, 0.018), (0.72, 0.018)):
        st = grid("sg", lambda u, w: bas(0.02 + 0.46 * u, kk + (w - 0.5) * hgt / 0.325, 0.004), 14, 1, GRIS); apply_mod(st, 'SOLIDIFY', thickness=0.004, offset=0); shade(st, 45); ps.append(st)
        q = bas(0.06 if sg > 0 else 0.44, kk, 0.010); ps.append(box("bc", q, (0.008, 0.024, 0.036), METAL, 0.003, (0, -sg * 0.45, 0)))
    gear.append(join("Chaussure_" + s, ps))
    cu = grid("tige", tige, 24, 8, PLAST, closed=True); apply_mod(cu, 'SOLIDIFY', thickness=0.005, offset=1); shade(cu, 45)
    li = grid("chausson", lambda u, w: tige(u, 0.80 + 0.32 * w, -0.004 - 0.006 * w), 24, 3, MOUSSE, closed=True); apply_mod(li, 'SOLIDIFY', thickness=0.010, offset=-1); shade(li, 60)
    ps = [cu, li]
    for ww, m, hh in ((0.30, GRIS, 0.09), (0.58, GRIS, 0.09), (0.86, SANGLE, 0.17)):
        lo, hi = (-0.27, 0.27) if m is GRIS else (-0.5, 0.5)
        st = grid("sg", lambda u, w: tige(lo + (hi - lo) * u, ww + (w - 0.5) * hh, 0.0065), 20, 1, m); apply_mod(st, 'SOLIDIFY', thickness=0.004, offset=0); shade(st, 45); ps.append(st)
        if m is GRIS: ps.append(box("bc", tige(sg * 0.19, ww, 0.013), (0.009, 0.036, 0.018), METAL, 0.003, (0, 0, sg * 0.35)))
    ps.append(tube("piv", [tige(sg * 0.25, 0.2, e) for e in (0.0, 0.004, 0.008)], 0.011, METAL, 16, False)); ps.append(tube("piv", [tige(-sg * 0.25, 0.2, e) for e in (0.0, 0.004, 0.008)], 0.011, METAL, 16, False))
    gear.append(join("Tige_" + s, ps))
# --- bâton : origine au creux de la main, pointe vers le bas
def lathe(name, prof, mat, n=10, flat=1.0):
    z, r = zip(*prof); o = grid(name, lambda u, w: (interp(w * (len(z) - 1), range(len(z)), r) * math.cos(2 * pi * u) * flat, interp(w * (len(z) - 1), range(len(z)), r) * math.sin(2 * pi * u), interp(w * (len(z) - 1), range(len(z)), z)), n, (len(z) - 1) * 2, mat, closed=True, cap=True)
    return shade(o, 50)
ps = [lathe("tube", [(-0.07, .0085), (-0.5, .008), (-1.08, .0055), (-1.17, .005)], ROUGE), lathe("tube2", [(-0.40, .0093), (-0.66, .0086)], COQUE),
      lathe("poignee", [(-0.085, .011), (-0.075, .0155), (-0.05, .0145), (-0.03, .017), (-0.01, .0148), (0.01, .017), (0.03, .015), (0.05, .0175), (0.068, .022), (0.080, .020), (0.086, .008)], NOIR, 12, 0.85),
      lathe("pointe", [(-1.165, .005), (-1.19, .0045), (-1.205, .0015)], METAL), lathe("moyeu", [(-1.10, .008), (-1.105, .013), (-1.125, .013), (-1.13, .008)], NOIR)]
rond = [(0.043 * math.cos(2 * pi * i / 40) * (1 + 0.05 * math.cos(2 * pi * i / 8)), 0.043 * math.sin(2 * pi * i / 40) * (1 + 0.05 * math.cos(2 * pi * i / 8)), -1.118) for i in range(40)]
ps.append(tube("rond", rond, (0.0045, 0.003), NOIR)); ps += [box("ray", (0.026 * math.cos(q), 0.026 * math.sin(q), -1.117), (0.034, 0.008, 0.005), NOIR, 0.0015, (0, 0, q)) for q in (0, pi / 2, pi, 3 * pi / 2)]
loop = [(0.004 * math.sin(3 * q), 0.018 + 0.040 * (1 - math.cos(q)) * 0.5, 0.070 - 0.075 * math.sin(q * 0.5) ** 1.0 - 0.018 * math.sin(q)) for q in np.linspace(0, 2 * pi, 36)]
ps.append(tube("dragonne", loop, (0.007, 0.0014), SANGLE, 8, False)); gear.append(join("Baton", ps))
bpy.ops.object.select_all(action='DESELECT')
for o in gear: bake_materials(o)
bpy.ops.object.select_all(action='DESELECT')
for o in gear: o.select_set(True); print("GEAR", o.name, len(o.data.vertices))
bpy.ops.export_scene.gltf(filepath=os.path.join(outdir, "gear.glb"), export_skins=False, **GLB)
