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
SNOW = (0.88, 0.91, 0.96)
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
conifer("Sapin0", 3, 6, 6, 0.40, G1, .50); conifer("Sapin1", 8, 7, 5, 0.34, G3, .42, .07, .9); conifer("Sapin2", 21, 4, 6, 0.42, G2, .60, .15, .8)
conifer("Loin0", 3, 3, 3, 0.40, G1, .50, simple=True); conifer("Loin1", 8, 4, 3, 0.34, G3, .42, .07, .9, True); conifer("Loin2", 21, 3, 3, 0.42, G2, .58, .15, .8, True)

def hull(r, n, box, off=Vector((0, 0, 0)), power=5):
    pts = []
    for _ in range(n):
        d = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized(); m = (abs(d.x) ** power + abs(d.y) ** power + abs(d.z) ** power) ** (1 / power); d /= m
        pts.append(Vector((d.x * box[0], d.y * box[1], d.z * box[2])) * r.uniform(.86, 1.05) + off)
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in pts]; res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS'); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(9), verts=bm.verts, edges=bm.edges)      # grandes facettes planes
    out = []
    for f in bm.faces:
        k = tint((0.27, 0.225, 0.215), r, .16); v = [x.co.copy() for x in f.verts]
        for i in range(1, len(v) - 1): out.append((v[0], v[i], v[i + 1], k))
    bm.free(); return out
r = random.Random(5)
build("Roche0", hull(r, 26, (1.0, .8, .75)))
build("Roche1", hull(r, 22, (.75, .7, 1.15)) + hull(r, 16, (.6, .55, .6), Vector((.75, .2, -.35))))
build("Roche2", hull(r, 24, (1.1, .65, .9)) + hull(r, 18, (.6, .6, 1.0), Vector((-.8, .15, .25))) + hull(r, 14, (.5, .5, .5), Vector((.5, -.6, -.4))))
build("Roche3", hull(r, 20, (.6, .55, 1.3)) + hull(r, 18, (.55, .5, .95), Vector((.75, .1, -.2))) + hull(r, 16, (.6, .5, .7), Vector((-.8, -.1, -.35))))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=sys.argv[-1], export_format='GLB', use_selection=True, export_yup=True, export_vertex_color='ACTIVE', export_animations=False)
