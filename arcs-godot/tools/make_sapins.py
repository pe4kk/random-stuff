"""Arbres de près, très détaillés : tronc, branches, rameaux, coussins de neige. Usage : python (avec bpy) make_sapins.py models/sapins.glb
Cinq niveaux par espèce (Pres 0-24 m, Moyen 24-60, Tuile 60-130, Loin 130-560, Tres au-delà) : même graine, donc mêmes branches et même silhouette.
Mêmes conventions que make_nature.py : une couleur unie par facette, hauteur 1, largeur en unités de Forest (x 0,58 h)."""
import bpy, sys, math, random
from mathutils import Vector as V
bpy.ops.wm.read_factory_settings(use_empty=True); mat = bpy.data.materials.new("sapins"); H = 14.0; UP = V((0, 0, 1))
SNOW = (0.83, 0.86, 0.91)
def build(name, T):
    P = []; F = []; C = []; sx = 1 / (H * .58)
    W = []
    for a, b, c, k, *u in T: W += u or [(-9, 0)] * 3; n = len(P); P += [(p.x * sx, p.y * sx, p.z / H) for p in (a, b, c)]; F.append((n, n + 1, n + 2)); C += [k] * 3
    me = bpy.data.meshes.new(name); me.from_pydata(P, [], F); me.materials.append(mat); ca = me.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
    for i, k in enumerate(C): ca.data[i].color = (*k, 1.0)
    if LV == 0: uv = me.uv_layers.new(name="UV"); [setattr(uv.data[i], 'uv', (q[0], 1 - q[1])) for i, q in enumerate(W)]
    me.color_attributes.active_color = ca; ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); print(name, len(F), "facettes")
def tint(c, r, a=.12): k = 1 + r.uniform(-a, a); return tuple(max(0, min(1, x * k)) for x in c)
def mul(c, k): return tuple(min(1, x * k) for x in c)
def snowc(r): return tint(SNOW, r, .025)
LV = 0      # niveau en cours
def tube(T, pts, rad, n, col, r, snow_side=None):
    """tronc ou branche : anneaux à n côtés, facettes d'écorce ; snow_side = côté plâtré de neige"""
    r = random.Random(r.random()); n = n if LV == 0 else max(3, n - 3 * LV)
    if LV >= 1 and n == 3 and len(pts) == 3 and rad[0] < .03: return
    R = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); u = d.cross(V((.13, .97, .2))).normalized(); w = d.cross(u); q = rad[i]
        R.append([p + (u * math.cos(6.2832 * (k + .5 * (i % 2)) / n) + w * math.sin(6.2832 * (k + .5 * (i % 2)) / n)) * q * r.uniform(.88, 1.12) for k in range(n)])
    for i in range(len(R) - 1):
        for k in range(n):
            a, b, c, d = R[i][k], R[i][(k + 1) % n], R[i + 1][(k + 1) % n], R[i + 1][k]; o = (a + b + c + d) / 4 - (pts[i] + pts[i + 1]) / 2
            for t in ((a, b, c), (a, c, d)):
                if (t[1] - t[0]).cross(t[2] - t[0]).dot(o) < 0: t = (t[0], t[2], t[1])
                sn = snow_side is not None and o.normalized().dot(snow_side) > .55 and r.random() < .75
                T.append((*t, snowc(r) if sn else tint(col, r, .28)))
def leaf(T, o, d, L, w, col, r, sag=.0):
    if LV == 0: w *= 1.45      # découpé en aiguilles dans le shader : plus large
    O, M_, E, K = (0, 0), (.45 * L, 0), (.42 * L, w), (L, 0)
    """rameau : palme pliée en long, dessus clair, dessous sombre"""
    s = d.cross(UP).normalized() * w; m = o + d * L * .45 + UP * (w * .30 - sag * L * .3); t = o + d * L - UP * sag * L; a = o + d * L * .42 + s - UP * (w * .35 + sag * L * .3); b = o + d * L * .42 - s - UP * (w * .35 + sag * L * .3)
    k = tint(col, r, .20); k2 = mul(k, 1.22); dk = mul(col, .42)
    if LV == 0: T += [(o, m, a, k, O, M_, E), (m, t, a, k2, M_, K, E), (o, b, m, k2, O, E, M_), (m, b, t, k, M_, E, K), (o, a, t, dk, O, E, K), (o, t, b, dk, O, K, E)]
    else: T += [(o, t, a, k), (o, b, t, k2), (o, a, t, dk), (o, t, b, dk)]
def pad(T, pts, wid, thick, r, cut=.0):
    """coussin de neige posé sur la branche : dos bombé, bords irréguliers, épaisseur visible"""
    if LV == 1: pts = pts[::2] if len(pts) > 4 else pts[::3] if len(pts) == 4 else pts
    if len(pts) == 2: pts = [pts[0], pts[0].lerp(pts[1], .55), pts[1]]
    n = len(pts); A = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized(); s = d.cross(UP).normalized(); f = i / (n - 1); e = math.sin(math.pi * min(1, .16 + f * .84)) ** .6 if i < n - 1 else .12
        w = wid * e * r.uniform(.78, 1.18); h = thick * e * r.uniform(.75, 1.2)
        A.append((p + s * w + UP * h * .15, p + s * w * .52 + UP * h, p - s * w * .52 + UP * h * r.uniform(.85, 1.1), p - s * w + UP * h * .15))
    for i in range(n - 1):
        for k in range(3):
            a, b, c, d = A[i][k], A[i][k + 1], A[i + 1][k + 1], A[i + 1][k]; T += [(a, c, b, snowc(r)), (a, d, c, snowc(r))]
        a, b, c, d = A[i][0], A[i][3], A[i + 1][3], A[i + 1][0]
        if LV == 0: T += [(a, b, c, mul(SNOW, .80)), (a, c, d, mul(SNOW, .80))]
    e = A[-1]; T += [(e[0], e[2], e[1], snowc(r)), (e[0], e[3], e[2], snowc(r))]; e = A[0]; T += [(e[0], e[1], e[2], snowc(r)), (e[0], e[2], e[3], snowc(r))]
def well(T, r, q=1.15):
    """pied de l'arbre : la neige se creuse autour du tronc et fait un bourrelet"""
    n = 11 if LV == 0 else 7; r = random.Random(r.random()); rg = []
    if LV == 2: return
    for q0, z in ((.20, -.10), (.62, .02), (1.05, .34), (1.75, -.12)):
        rg.append([V((math.cos(6.2832 * (i + .5 * (len(rg) % 2)) / n), math.sin(6.2832 * (i + .5 * (len(rg) % 2)) / n), 0)) * q0 * q * r.uniform(.9, 1.12) + UP * (z + .4 + r.uniform(-.05, .06)) for i in range(n)])
    for a, b in zip(rg, rg[1:]):
        for i in range(n):
            j = (i + 1) % n
            for t in ((a[i], b[i], b[j]), (a[i], b[j], a[j])):
                if (t[1] - t[0]).cross(t[2] - t[0]).z < 0: t = (t[0], t[2], t[1])
                T.append((*t, snowc(r)))
def bough(T, r, o, az, L, rise, droop, col, snowy, wood, dense=1.0, lift=.22):
    """branche d'épicéa : arête courbe, rameaux de plus en plus courts vers la pointe, neige par-dessus"""
    r = random.Random(r.random()); d = V((math.cos(az), math.sin(az), 0)); n = 6; pts = []; white = r.random() < snowy[0]
    for i in range(n + 1): f = i / n; pts.append(o + d * L * f + V((-d.y, d.x, 0)) * math.sin(f * 3) * L * .05 * r.choice((-1, 1)) + UP * L * (rise * f - droop * f ** 1.7 + lift * max(0, f - .72) ** 1.5))
    if LV == 2:                                        # une palme par branche, neige sur le dos
        s = V((-d.y, d.x, 0)) * L * .36; m = pts[3] + UP * .10; e = pts[6]; A, B = pts[4] + s - UP * .12 * L, pts[4] - s - UP * .12 * L; g = tint(col, r, .16); c = snowc(r) if white else mul(g, 1.15); big = snowy[1] > 1
        T.extend([(o, B, m, c), (o, m, A, c), (m, B, e, c if big and white else mul(g, 1.3)), (m, e, A, mul(g, 1.1)), (o, A, e, mul(col, .42)), (o, e, B, mul(col, .42))]); return
    if L > .9 and LV == 0: tube(T, pts[:4], [.045, .036, .026, .015], 3, wood, r)
    m = max(5, int(L * 5.6 * dense)) if LV == 0 else max(3, int(L * 2.3))
    for i in range(m):
        f = .14 + .84 * (i + .5) / m; k = min(n - 1, int(f * n)); p = pts[k].lerp(pts[k + 1], f * n - k); ax = (pts[k + 1] - pts[k]).normalized(); sd = V((-d.y, d.x, 0)); ll = L * (.50 * (1 - f) ** .75 + .10) * r.uniform(.8, 1.2) + .10
        for s in (-1, 1): leaf(T, p - UP * .01, (ax * r.uniform(.55, .85) + sd * s + UP * r.uniform(-.22, -.02)).normalized(), ll, (.028 + ll * .072) * (1 if LV == 0 else 2.1), mul(col, .8 + .5 * f), r, .24)
    leaf(T, pts[-2], (pts[-1] - pts[-2]).normalized(), L * .16 + .14, .035 + L * .018, mul(col, 1.35), r)
    if white:
        a = r.uniform(.08, .2); b = r.uniform(.72, .95); q = [pts[0].lerp(pts[0], 0)] * 0
        for i in range(6): f = a + (b - a) * i / 5; k = min(n - 1, int(f * n)); q.append(pts[k].lerp(pts[k + 1], f * n - k) + UP * .03)
        pad(T, q, (.10 + L * .16) * snowy[1], (.055 + L * .05) * snowy[2], r)
        for _ in range(int(3 * snowy[1]) if LV == 0 else 0):                      # paquets posés sur les rameaux de côté
            f = r.uniform(.25, .7); k = int(f * n); p = pts[k]; s = V((-d.y, d.x, 0)) * r.choice((-1, 1)); e = L * (.42 * (1 - f)) * r.uniform(.6, 1); pad(T, [p + s * e * t + d * e * t * .6 - UP * (e * .10 * t - .05) for t in (.25, .55, .8, 1.0)], (.05 + L * .055) * snowy[1], (.04 + L * .025) * snowy[2], r)
WOOD, BARK, G = (.12, .068, .045), (.135, .078, .055), (.030, .105, .070)
def spruce(name, col_far, seed, width, col, snowy, droop, whorls=15, per=7, bare=.07):
    if LV > 2: return far(name, seed, width, col_far, snowy[1])
    r = random.Random(seed); T = []; lean = V((r.uniform(-.02, .02), r.uniform(-.02, .02), 1)); wind = V((-.8, .5, .1)).normalized()
    tube(T, [lean * z for z in (0, .5, 1.5, 3.2, 6, 9, 11.8, 13.3)], [.30, .22, .19, .165, .125, .08, .04, .015], 8, BARK, r, wind); well(T, r)
    for i in range(7):      # branches mortes en bas
        a = r.uniform(0, 6.28); z = r.uniform(.8, 2.0); d = V((math.cos(a), math.sin(a), r.uniform(-.35, .0))); tube(T, [lean * z + d * q for q in (.1, .5, .8 + r.uniform(0, .5))], [.022, .014, .004], 3, mul(WOOD, .8), r)
    for w in range(whorls):
        f = w / whorls; z = H * (bare + (.955 - bare) * f ** .93) + .3; R = width * (1 - f) ** .82 + .24; k = max(4, round(per * (1 - f * .35))); rot = w * 2.4 + r.uniform(0, 1)
        for i in range(k):
            bough(T, r, lean * (z + r.uniform(-.22, .22)), rot + 6.2832 * (i + r.uniform(-.2, .2)) / k, R * r.uniform(.78, 1.12), .10 + .30 * f, droop * (1 - f * .45) + r.uniform(-.05, .05), col, snowy, WOOD, 1.0 if R > 1.2 else 1.3)
    top = lean * 13.25
    for i in range(5): leaf(T, top - UP * .15, V((math.cos(i * 1.257), math.sin(i * 1.257), .55)).normalized(), .34, .05, mul(col, 1.3), r)
    leaf(T, top, V((.03, .02, 1)).normalized(), .8, .05, mul(col, 1.4), r); leaf(T, top, V((.02, .9, 9)).normalized(), .7, .05, mul(col, 1.3), r)
    if snowy[1] > .9: pad(T, [top + V((-.12, 0, .15)), top + V((-.04, 0, .30)), top + V((.05, 0, .33)), top + V((.13, 0, .2))], .13, .14, r)
    build(name, T)
def tuft(T, r, c, q, col, snow):
    """touffe d'aiguilles de pin : aigrette de lames autour d'un centre, calotte de neige"""
    r = random.Random(r.random())
    if LV == 2:                                        # touffe = petit diamant
        k = tint(col, r, .2); w = q * 1.05; P = [c + V((math.cos(a) * w, math.sin(a) * w, 0)) for a in (.4, 2.5, 4.6)]; u = c + UP * q * .8; b = c - UP * q * .7
        for j in range(3): A, B = P[j], P[(j + 1) % 3]; T += [(A, B, u, snowc(r) if snow and j != 1 else mul(k, 1.2)), (B, A, b, mul(k, .6))]
        return
    n = 22 if LV == 0 else 7; fat = 1 if LV == 0 else 2.3
    for i in range(n):
        z = 1 - 1.55 * (i + .5) / n; a = i * 2.39996; s = math.sqrt(max(0, 1 - z * z)); d = V((s * math.cos(a), s * math.sin(a), z)); u = d.cross(V((.3, .2, .9))).normalized() * q * .105 * fat; w = d.cross(u).normalized() * q * .105 * fat; t = c + d * q * r.uniform(.85, 1.25); b = c + d * q * .12; k = tint(mul(col, .75 + .55 * max(0, z)), r, .22)
        P = [b + u, b - u * .5 + w * .87, b - u * .5 - w * .87]
        for j in range(3):
            A, B = P[j], P[(j + 1) % 3]; tr = (A, B, t)
            if (B - A).cross(t - A).dot((A + B) / 2 - b) < 0: tr = (B, A, t)
            T.append((*tr, k))
    if snow > 0: pad(T, [c + V((x * q * snow, r.uniform(-.1, .1) * q, q * (.62 - .25 * x * x))) for x in (-.85, -.4, .1, .5, .9)], q * .62 * snow, q * .42 * snow, r)
def cembro(name, seed, width, col, snow):
    if LV > 2: return far(name, seed, width, col, .8, "rond")
    r = random.Random(seed); T = []; wind = V((-.8, .5, .1)).normalized(); axis = lambda z: V((.25 * math.sin(z * .45), .2 * math.sin(z * .6 + 1), z)); tube(T, [axis(z) for z in (0, .6, 2, 4, 6.5, 9, 11.5, 13)], [.42, .31, .27, .24, .19, .13, .07, .02], 8, (.17, .105, .075), r, wind); well(T, r, 1.3)
    for w in range(12):
        f = w / 12; z = H * (.14 + .80 * f); R = width * (math.sin(math.pi * (.20 + .72 * f)) ** .8) * (1 - .25 * f) + .1; k = 5 if f < .7 else 4
        for i in range(k):
            a = w * 2.1 + 6.2832 * (i + r.uniform(-.25, .25)) / k; L = R * r.uniform(.7, 1.15); d = V((math.cos(a), math.sin(a), 0)); o = axis(z + r.uniform(-.3, .3)); up = r.uniform(.18, .42); P = [o, o + d * L * .4 + UP * L * .02, o + d * L * .75 + UP * L * up * .5, o + d * L + UP * L * up]
            tube(T, P, [.075, .055, .035, .012], 4, (.15, .09, .065), r)
            for q, p in list(((.42, P[3]), (.38, P[2]), (.34, P[2].lerp(P[3], .5) + V((-d.y, d.x, 0)) * .38), (.34, P[2].lerp(P[3], .3) - V((-d.y, d.x, 0)) * .36), (.30, P[1].lerp(P[2], .5) + UP * .12)))[:5 if LV < 2 else 2]: tuft(T, r, p, q * (1.15 - .25 * f) * min(1, .5 + L * .35) * (1 if LV < 2 else 1.55), col, snow if r.random() < .75 else 0)
    for z, q in ((12.5, .42), (13.1, .36), (13.6, .26)): tuft(T, r, axis(z), q, col, snow * .8)
    build(name, T)
def larch(name, seed, width, snow):
    if LV > 2: return far(name, seed, width, (.20, .125, .085), .6, "nu")
    r = random.Random(seed); T = []; wood = (.26, .145, .075); wind = V((-.8, .5, .1)).normalized(); axis = lambda z: V((.12 * math.sin(z * .5), .10 * math.sin(z * .7), z)); tube(T, [axis(z) for z in (0, .5, 1.5, 3.5, 6, 9, 12, 13.8)], [.34, .25, .21, .18, .14, .09, .04, .008], 8, (.20, .115, .075), r, wind); well(T, r)
    for w in range(24):
        f = w / 24; z = H * (.13 + .84 * f); R = width * (1 - f) ** .8 + .25
        for i in range(5):
            a = w * 2.4 + 6.2832 * (i + r.uniform(-.3, .3)) / 5; L = R * r.uniform(.65, 1.15); d = V((math.cos(a), math.sin(a), 0)); s = V((-d.y, d.x, 0)); o = axis(z + r.uniform(-.2, .2)); P = [o + d * L * q + UP * L * (.10 * q - .30 * q * q + .16 * max(0, q - .6)) + s * L * .05 * math.sin(q * 5 + i) for q in (0, .35, .7, 1)]
            if LV < 2: tube(T, P, [.038, .026, .016, .004], 3, wood, r)
            r2 = r; r = random.Random(r2.random())
            if LV == 2:                                # branche = lame à deux faces
                e = P[3]; u = V((0, 0, .055)); c = tint(wood, r, .2); T += [(P[0] + u, P[1] - u, P[2] + u * .5, c), (P[1] - u, P[0] + u, P[2] + u * .5, snowc(r) if i % 2 else c), (P[1] + u * .6, P[2] - u, e, c), (P[2] - u, P[1] + u * .6, e, c)]; r = r2; continue
            for q in (.22, .34, .46, .58, .70, .80, .90) if LV == 0 else (.34, .62, .85):       # brindilles pendantes, bourgeons dorés
                k = min(2, int(q * 3)); p = P[k].lerp(P[k + 1], q * 3 - k)
                for sg in (-1, 1): e = p + (s * sg * .8 + d * .7 - UP * r.uniform(.2, .8)) * L * .28 * (1.15 - q); u = V((0, 0, .017)); c = tint((.36, .205, .095), r, .25); T += [(p + u, p - u, e, c), (p - u, p + u, e, c)]
            if r.random() < snow: pad(T, [P[0].lerp(P[1], .3) + UP * .03, P[1] + UP * .03, P[1].lerp(P[2], .6) + UP * .025, P[2].lerp(P[3], .4) + UP * .02], .055 + L * .012, .06, r)
            r = r2
    build(name, T)
def far(name, seed, width, col, snow, kind="cone"):
    """silhouettes lointaines : quelques étages, puis trois faces"""
    r = random.Random(seed); T = []; mid = LV == 3; W = width * 1.02; tr = .35 if kind != "cone" else .12
    if mid: tube(T, [V((0, 0, 0)), V((0, 0, H * (.3 if kind == "cone" else .8))), V((0, 0, H * .97))], [.26, .16, .02], 3, BARK if kind == "cone" else (.17, .105, .075), r)
    N = (7 if kind == "cone" else 6) if mid else 2; S = 5 if mid else 3
    for t in range(N):
        f = t / N; z0 = H * (.09 + .90 * f) if kind != "rond" else H * (.16 + .80 * f); z1 = min(H, z0 + H * .9 / N * (1.55 if kind == "cone" else 1.0))
        q = W * ((1 - f) ** .85 + .06) if kind != "rond" else W * (math.sin(math.pi * (.24 + .66 * f)) ** .8) * (1 - .25 * f)
        if kind == "nu": q *= .8; z1 = z0 + H * (.035 if mid else .10)
        ro = r.uniform(0, 6.28); ap = V((0, 0, z1)); R = [V((math.cos(ro + 6.2832 * i / S) * q, math.sin(ro + 6.2832 * i / S) * q, z0 - (.25 if kind == "cone" else -.1) * (1 - f) + r.uniform(-.15, .15))) for i in range(S)]; un = V((0, 0, z0 - (.7 if kind == "rond" else -.2)))
        for i in range(S):
            a, b = R[i], R[(i + 1) % S]; k = min(.93, max(.15, .30 + .30 * snow + r.uniform(-.1, .1))); ma, mb = ap.lerp(a, k), ap.lerp(b, k); g = tint(col, r, .15)
            if kind == "cone" and mid:                # étage en étoile : pointes de branches et creux, au lieu de disques empilés
                am = ro + 6.2832 * (i + .5) / S; v0, v1 = (V((math.cos(am + e) * q * .52, math.sin(am + e) * q * .52, z0 + H * .030 * (1 - .5 * f))) for e in (-6.2832 / S, 0)); tip = a * r.uniform(.92, 1.16) + UP * (0 - (a.z * .02)) - UP * H * .012 * r.random(); ks = k * r.uniform(.75, 1.3)
                T += [(ap, v0, tip, g), (ap, tip, v1, mul(g, 1.12)), (ap + UP * .02, v0.lerp(ap, 1 - ks * .9) + UP * .05, tip.lerp(ap, 1 - ks) + UP * .07, snowc(r)), (ap + UP * .02, tip.lerp(ap, 1 - ks) + UP * .07, v1.lerp(ap, 1 - ks * .9) + UP * .05, snowc(r)), (v0, un, tip, mul(col, .42)), (tip, un, v1, mul(col, .42))]
                continue
            if kind == "nu":                          # branches nues : dents fines, le ciel passe entre
                if mid: c = (a + b) / 2; e = c * .15 + ap * .85; w = (b - a) * .10; T += [(ap, a, a.lerp(ap, .5) - UP * .22, g), (a, ap, a.lerp(ap, .5) - UP * .22, mul(SNOW, .9) if i % 2 else g), (ap, c, c.lerp(ap, .5) - UP * .2, g), (c, ap, c.lerp(ap, .5) - UP * .2, g)]
                else: T += [(V((0, 0, z0)), a * .35, V((0, 0, min(H, z0 + H * .55))), g), (a * .35, V((0, 0, z0)), V((0, 0, min(H, z0 + H * .55))), g)]
                continue
            T += [(ma, a, b, g), (ma, b, mb, g), (ap, ma, mb, snowc(r))]
            if mid: T.append((un, b, a, mul(col, .42)))
    build(name, T)
for LV, L in enumerate(("Pres", "Moyen", "Tuile", "Loin", "Tres")):
    spruce(L + "Poudre", G, 3, 3.0, G, (.80, .75, .85), .42)
    spruce(L + "Charge", (.034, .100, .078), 5, 3.0, (.034, .100, .078), (1.0, 1.55, 2.3), .66, 13, 7)
    cembro(L + "Cembro", 7, 2.7, (.045, .125, .070), .75)
    larch(L + "Meleze", 9, 3.0, .8)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format='GLB', use_selection=True, export_yup=True, export_vertex_color='ACTIVE', export_animations=False)
