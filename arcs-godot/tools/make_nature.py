"""Végétation et rochers à facettes (style low-poly), modélisés dans Blender. Usage : python (avec bpy) make_nature.py models/nature.glb
Couleurs portées par les sommets, une couleur unie par facette. Z haut ; sapins de hauteur 1, rochers de rayon ~1."""
import bpy, bmesh, sys, math, random
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new("nature")

def build(name, tris):
    """tris : liste de (a, b, c, couleur) ; sommets non partagés = facettes franches"""
    V = []; F = []; col = []
    for a, b, c, k in tris:
        n = len(V); V += [a, b, c]; F.append((n, n + 1, n + 2)); col += [k] * 3
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in V], [], F); me.materials.append(mat)
    ca = me.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER'); 
    for i, k in enumerate(col): ca.data[i].color = (*k, 1.0)
    me.color_attributes.active_color = ca
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); print(name, len(F))

def tint(c, r, amt=0.10):
    k = 1 + r.uniform(-amt, amt); return tuple(max(0, min(1, x * k)) for x in c)
BARK = (0.115, 0.06, 0.04)
SNOW = (0.83, 0.86, 0.91)
def conifer(name, seed, tiers, sides, width, green, snow=0.62, bare=0.10, shape=1.0, simple=False):
    r = random.Random(seed); T = []
    n = 5
    for i in range(n):
        a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n; q = 0.026
        p = [Vector((q * math.cos(a), q * math.sin(a), 0)), Vector((q * math.cos(b), q * math.sin(b), 0)), Vector((q * .8 * math.cos(b), q * .8 * math.sin(b), bare + .1)), Vector((q * .8 * math.cos(a), q * .8 * math.sin(a), bare + .1))]
        T += [(p[0], p[1], p[2], tint(BARK, r)), (p[0], p[2], p[3], tint(BARK, r))]
    lean = Vector((r.uniform(-.02, .02), r.uniform(-.02, .02), 0))
    for t in range(tiers):
        f = t / tiers; f1 = (t + 1) / tiers
        zb = bare + (1 - bare) * f ** 0.94; zt = bare + (1 - bare) * min(1.0, f1 ** 0.94 + 0.55 / tiers) if t < tiers - 1 else 1.0
        R = width * (1 - f) ** shape * (1 + r.uniform(-.06, .06)) + 0.025; rot = r.uniform(0, 6.28)
        c = lean * zb * 2; apex = Vector((c.x, c.y, zt)); m = sides * 2; ring = []
        for i in range(m):
            a = rot + 2 * math.pi * i / m; out = i % 2 == 0; q = R * (1.0 if out else 0.74) * (1 + r.uniform(-.09, .09))
            ring.append(Vector((c.x + q * math.cos(a), c.y + q * math.sin(a), zb + (-0.030 if out else 0.012) * (1.5 - f) + r.uniform(-.006, .006))))
        under = Vector((c.x, c.y, zb + 0.035)); shade = 0.72 + 0.42 * f
        for i in range(m):
            a, b = ring[i], ring[(i + 1) % m]
            k = snow + r.uniform(-.16, .12) + 0.08 * f                       # part enneigée de la facette, depuis la pointe
            k = max(0.2, min(0.93, k)); ma, mb = apex.lerp(a, k), apex.lerp(b, max(.2, min(.95, k + r.uniform(-.14, .14))))
            g = tint(tuple(x * shade for x in green), r, .13)
            T += [(ma, a, b, g), (ma, b, mb, g), (apex, ma, mb, tint(SNOW, r, .03))]
            if not simple: T.append((under, b, a, tuple(x * .38 for x in green)))
    build(name, T)
G1, G2, G3 = (0.045, 0.135, 0.105), (0.06, 0.155, 0.09), (0.035, 0.105, 0.10)
def trunk(r, bare, q=.022):
    T = []
    for i in range(5):
        a, b = 2 * math.pi * i / 5, 2 * math.pi * (i + 1) / 5; A, B = Vector((math.cos(a), math.sin(a), 0)) * q, Vector((math.cos(b), math.sin(b), 0)) * q; up = Vector((0, 0, bare + .12))
        T += [(A, B, B * .7 + up, tint(BARK, r)), (A, B * .7 + up, A * .7 + up, tint(BARK, r))]
    return T
def cones(name, seed, tiers, sides, width, green, cap, bare=.09, over=.9, wave=.0, taper=1.0, droop=.0, under=True):
    """étages en cônes nets : la neige coiffe chaque étage (cap = part enneigée), lisière régulière"""
    r = random.Random(seed); T = trunk(r, bare); lean = Vector((r.uniform(-.012, .012), r.uniform(-.012, .012), 0))
    for t in range(tiers):
        f = t / tiers; zb = bare + (1 - bare) * f; zt = min(1.0, zb + (1 - bare) / tiers * (1 + over)) if t < tiers - 1 else 1.0
        R = width * (1 - f) ** taper + .018; rot = t * 1.1 + r.uniform(0, .5); c = lean * zb; ap = Vector((c.x, c.y, zt)); ring = []
        for i in range(sides):
            a = rot + 2 * math.pi * i / sides; q = R * (1 + r.uniform(-.05, .05)); ring.append(Vector((c.x + q * math.cos(a), c.y + q * math.sin(a), zb - droop * R + wave * (i % 2) * (1 - f))))
        g0 = tuple(x * (.78 + .40 * f) for x in green); ku = [min(.95, max(.12, cap + r.uniform(-.07, .07))) for _ in ring]; un = Vector((c.x, c.y, zb + .03))
        for i in range(sides):
            b = (i + 1) % sides; ma, mb = ap.lerp(ring[i], ku[i]), ap.lerp(ring[b], ku[b]); g = tint(g0, r, .10)
            T += [(ma, ring[i], ring[b], g), (ma, ring[b], mb, g), (ap, ma, mb, tint(SNOW, r, .02))]
            if under: T.append((un, ring[b], ring[i], tuple(x * .36 for x in green)))
    build(name, T)
def boughs(name, seed, whorls, per, width, green, snowy, bare=.08, droop=.34, taper=.9):
    """vraies branches : à chaque étage, des palmes qui retombent, neige sur le dos, pointe verte"""
    r = random.Random(seed); T = trunk(r, .30, .020); n = 5                      # cœur sombre : on ne voit pas au travers
    for i in range(n):
        a, b = 6.2832 * i / n, 6.2832 * (i + 1) / n; q = width * .34; T.append((Vector((0, 0, .97)), Vector((q * math.cos(a), q * math.sin(a), bare + .05)), Vector((q * math.cos(b), q * math.sin(b), bare + .05)), tuple(x * .45 for x in green)))
    for w in range(whorls):
        f = w / whorls; z = bare + (1 - bare) * (f ** .92) + .055; R = width * (1 - f) ** taper + .03; k = max(4, round(per * (1 - f * .45))); rot = w * 2.4 + r.uniform(0, 1)
        for i in range(k):
            a = rot + 6.2832 * (i + r.uniform(-.16, .16)) / k; L = R * r.uniform(.82, 1.12); u = Vector((math.cos(a), math.sin(a), 0)); v = Vector((-u.y, u.x, 0)); dz = L * (droop + r.uniform(-.07, .07)); wd = L * r.uniform(.30, .38) + .012; z0 = z + r.uniform(-.010, .010)
            o = Vector((0, 0, z0 + .030)); m = u * L * .56 + Vector((0, 0, z0 + .018 - dz * .38)); tip = u * L + Vector((0, 0, z0 - dz)); A = u * L * .60 + v * wd + Vector((0, 0, z0 - dz * .62 - .010)); B = u * L * .60 - v * wd + Vector((0, 0, z0 - dz * .62 - .010))
            g = tint(tuple(x * (.80 + .45 * f) for x in green), r, .14); sn = r.random() < snowy; c1 = tint(SNOW, r, .03) if sn else g
            T += [(o, B, m, c1), (o, m, A, c1), (m, B, tip, g), (m, tip, A, tuple(x * 1.14 for x in g)), (o, A, B, tuple(x * .40 for x in green)), (B, A, tip, tuple(x * .40 for x in green))]
    for q0, z0, z1 in ((.050, .84, .95), (.032, .90, 1.0)):
        for i in range(5):
            a, b = 6.2832 * i / 5 + z0, 6.2832 * (i + 1) / 5 + z0; T.append((Vector((0, 0, z1)), Vector((q0 * math.cos(a), q0 * math.sin(a), z0)), Vector((q0 * math.cos(b), q0 * math.sin(b), z0)), tint(SNOW if (i % 5) / 5 < snowy - .25 else tuple(x * 1.2 for x in green), r, .06)))
    build(name, T)
def far_tree(name, g, w, k):
    r = random.Random(1); T = []; top = Vector((0, 0, 1))
    for lo, hi, q in ((.08, .62, 1.0), (.42, 1.0, .66)):
        R = [Vector((w * q * math.cos(a), w * q * math.sin(a), lo)) for a in (0.3, 2.4, 4.5)]; ap = Vector((0, 0, hi))
        for i in range(3):
            a, b = R[i], R[(i + 1) % 3]; ma, mb = ap.lerp(a, k), ap.lerp(b, k); T += [(ma, a, b, tint(g, r)), (ma, b, mb, tint(g, r)), (ap, ma, mb, SNOW)]
    build(name, T)
# cinq familles d'arbres, au choix dans Réglages ; chacune donne trois espèces et trois niveaux de détail
D1, D2, D3 = (0.030, 0.105, 0.075), (0.045, 0.125, 0.070), (0.026, 0.085, 0.078)
for STYLE in "ABCDE":
    if STYLE == "A":      # jupes en étoile
        conifer("Sapin0_" + STYLE, 3, 7, 6, 0.40, G1, .63); conifer("Sapin1_" + STYLE, 8, 8, 5, 0.34, G3, .56, .07, .9); conifer("Sapin2_" + STYLE, 21, 4, 6, 0.42, G2, .60, .15, .8)
        conifer("Loin0_" + STYLE, 3, 3, 3, 0.40, G1, .63, simple=True); conifer("Loin1_" + STYLE, 8, 4, 3, 0.34, G3, .56, .07, .9, True); conifer("Loin2_" + STYLE, 21, 3, 3, 0.42, G2, .58, .15, .8, True); FAR = ((G1, .36, .62), (G3, .30, .57), (G2, .38, .60))
    elif STYLE == "B":    # cônes nets et graphiques
        cones("Sapin0_" + STYLE, 3, 5, 8, .37, G1, .50); cones("Sapin1_" + STYLE, 8, 6, 7, .31, G3, .46); cones("Sapin2_" + STYLE, 21, 4, 8, .37, G2, .48, .13)
        cones("Loin0_" + STYLE, 3, 5, 5, .37, G1, .50, under=False); cones("Loin1_" + STYLE, 8, 5, 5, .31, G3, .46, under=False); cones("Loin2_" + STYLE, 21, 4, 5, .37, G2, .48, .13, under=False); FAR = ((G1, .34, .52), (G3, .29, .48), (G2, .35, .50))
    elif STYLE == "C":    # épicéas de montagne, branches qui retombent
        boughs("Sapin0_" + STYLE, 3, 11, 8, .33, D1, .62); boughs("Sapin1_" + STYLE, 8, 13, 7, .27, D3, .55); boughs("Sapin2_" + STYLE, 21, 8, 8, .36, D2, .60, .10)
        conifer("Loin0_" + STYLE, 3, 6, 4, .33, D1, .50, .08, .9, True); conifer("Loin1_" + STYLE, 8, 7, 4, .27, D3, .46, .07, .9, True); conifer("Loin2_" + STYLE, 21, 5, 4, .36, D2, .48, .10, .9, True); FAR = ((D1, .29, .50), (D3, .24, .46), (D2, .32, .48))
    elif STYLE == "D":    # flèches élancées et sombres, peu de neige
        cones("Sapin0_" + STYLE, 3, 10, 7, .25, D1, .34, over=.75, wave=.012, droop=.16, taper=.85); cones("Sapin1_" + STYLE, 8, 12, 6, .20, D3, .30, over=.75, wave=.012, droop=.16, taper=.8); cones("Sapin2_" + STYLE, 21, 8, 7, .28, D2, .34, over=.75, wave=.012, droop=.16)
        cones("Loin0_" + STYLE, 3, 6, 5, .24, D1, .34, under=False, taper=.85); cones("Loin1_" + STYLE, 8, 7, 5, .20, D3, .30, under=False, taper=.8); cones("Loin2_" + STYLE, 21, 5, 5, .27, D2, .34, under=False); FAR = ((D1, .22, .32), (D3, .18, .28), (D2, .25, .32))
    else:                 # E : branches chargées de neige fraîche
        boughs("Sapin0_" + STYLE, 3, 9, 8, .36, G1, .94, droop=.46); boughs("Sapin1_" + STYLE, 8, 11, 7, .30, G3, .92, droop=.46); boughs("Sapin2_" + STYLE, 21, 7, 8, .38, G2, .93, .10, droop=.42)
        conifer("Loin0_" + STYLE, 3, 5, 4, .36, G1, .68, .08, .9, True); conifer("Loin1_" + STYLE, 8, 6, 4, .30, G3, .66, .07, .9, True); conifer("Loin2_" + STYLE, 21, 4, 4, .38, G2, .66, .10, .9, True); FAR = ((G1, .32, .68), (G3, .27, .66), (G2, .34, .66))
    for i, q in enumerate(FAR): far_tree("Tres%d_%s" % (i, STYLE), *q)

def shard(r, c, w, h, lean, tip=0.16, n=5, steps=()):
    """éclat de roche : base anguleuse, sommet pointu ou en biseau, arêtes vives"""
    c = Vector(c); lean = Vector(lean); rot = r.uniform(0, 6.28); pts = []
    for k, (z, q) in enumerate(((-.55, 1.0), (r.uniform(.25, .45), r.uniform(.66, .86)))):
        for i in range(n):
            a = rot + 2 * math.pi * (i + r.uniform(-.22, .22)) / n + k * .3; pts.append(c + Vector((w[0] * q * math.cos(a), w[1] * q * math.sin(a), h * z)) + lean * h * z)
    a = r.uniform(0, 6.28); e = Vector((math.cos(a) * w[0], math.sin(a) * w[1], 0)) * tip * 1.6
    pts += [c + Vector((0, 0, h)) + lean * h + e, c + Vector((0, 0, h * r.uniform(.80, .93))) + lean * h - e, c + Vector((0, 0, h * r.uniform(.7, .85))) + lean * h + Vector((e.y, -e.x, 0))]
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in pts]; bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS'); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for z, q in steps:            # gradin : tout ce qui dépasse le plan rentre d'un cran, la marche garde la neige
        up = lambda f: f.calc_center_median().z > c.z + h * z
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=c + Vector((0, 0, h * z)), plane_no=(0, 0, 1)); F = [f for f in bm.faces if up(f)]
        if not F: continue
        bmesh.ops.split(bm, geom=F); T = {v for f in bm.faces if up(f) for v in f.verts}; m = sum((v.co for v in T), Vector()) / len(T); a = r.uniform(0, 6.28)
        rim = [e for e in bm.edges if e.is_boundary and not any(v in T for v in e.verts)]
        for v in T: v.co = Vector((m.x + (v.co.x - m.x) * q + math.cos(a) * w[0] * .05, m.y + (v.co.y - m.y) * q + math.sin(a) * w[1] * .05, v.co.z - .01 * h))
        bmesh.ops.holes_fill(bm, edges=rim, sides=0); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            if abs(f.normal.z) > .98 and abs(f.calc_center_median().z - c.z - h * z) < .02 * h and f.normal.z < 0: f.normal_flip()
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(6), verts=bm.verts, edges=bm.edges); out = []
    for f in bm.faces:
        k = tint((0.205, 0.195, 0.212), r, .28); v = [x.co.copy() for x in f.verts]
        for i in range(1, len(v) - 1): out.append((v[0], v[i], v[i + 1], k))
    bm.free(); return out
r = random.Random(12)
def drift(q, sx=1.0, n=9):
    """talus de neige soufflée au pied : le rocher sort de la neige au lieu d'être posé dessus"""
    o = []; R = []; I = []
    for i in range(n):
        a = 6.283 * i / n; k = r.uniform(.88, 1.15) * (1.35 if math.cos(a - .8) > .4 else 1.0)
        R.append(Vector((q * 1.35 * k * sx * math.cos(a), q * 1.35 * k * math.sin(a), -.25))); I.append(Vector((q * .62 * sx * math.cos(a), q * .62 * math.sin(a), .26 + r.uniform(-.05, .05))))
    for i in range(n):
        b = (i + 1) % n; o += [(R[i], R[b], I[b], tint(SNOW, r, .02)), (R[i], I[b], I[i], tint(SNOW, r, .02))]
    return o
def block(c, w, h, lean, tip=.42, n=6):
    """rocher trapu : corps en biseau, plus une épaule plus basse qui fait une marche"""
    a = r.uniform(0, 6.28); o = Vector((math.cos(a) * w[0], math.sin(a) * w[1], 0)) * .62; c = Vector(c)
    return shard(r, c, w, h, lean, tip, n, STEPS) + shard(r, c + o, (w[0] * .72, w[1] * .74), h * r.uniform(.46, .62), lean, tip * 1.15, 5)
def pair(i, make):
    """gros blocs à gradins, petits blocs simples (même silhouette)"""
    global STEPS; s = r.getstate(); STEPS = ((.34, .90), (.66, .88)); build("Roche%d" % i, make()); r.setstate(s); STEPS = (); build("Petite%d" % i, make())
STEPS = ()
pair(0, lambda: block((0, 0, 0), (.80, .66), .95, (.25, .05, 0)) + shard(r, (.75, .25, -.1), (.42, .4), .45, (.3, .1, 0), .5))
pair(1, lambda: block((0, 0, 0), (.62, .55), 1.45, (.20, 0, 0), .30) + shard(r, (-.65, .15, -.05), (.5, .42), .75, (.14, .05, 0), .45))
pair(2, lambda: block((0, 0, 0), (1.10, .62), .66, (.35, .1, 0), .55) + shard(r, (-.75, .35, 0), (.45, .45), .62, (.2, 0, 0), .5))
pair(3, lambda: block((0, 0, 0), (.85, .6), 1.05, (.22, .05, 0), .45) + shard(r, (.2, -.65, -.12), (.42, .38), .42, (.3, 0, 0), .5))
build("Talus", drift(1.0, 1.2, 9))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format='GLB', use_selection=True, export_yup=True, export_vertex_color='ACTIVE', export_animations=False)
