"""Choses à découvrir hors des pistes, à facettes. Usage : python (avec bpy) make_monde.py models/monde.glb
Mêmes règles que make_station.py : Z haut, avant = -Y ; (1,0,1) = teinte de l'exemplaire, (1,1,0) = lumière allumée le soir."""
import os, sys, math, random
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_station.py")).read()
exec(src[:src.index("JACK = [")])      # mêmes outils de modelage
from mathutils import noise
LAMP = (1.0, 1.0, 0.0); STONE = (.23, .215, .21); STONE2 = (.33, .31, .30); STONE3 = (.15, .145, .15); PLANK = (.27, .15, .08); OLD = (.24, .19, .15); ICE = (.36, .62, .80); ICE2 = (.55, .77, .90); GOLD = (.85, .47, .06); ORANGE = (.80, .20, .02); FUR = (.25, .145, .075); FUR2 = (.42, .29, .18); HORN = (.13, .10, .085)
def rock(m, c, r, col, seed, sc=(1, 1, 1), sub=1):
    """bloc à facettes irrégulier"""
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    for v in bm.verts:
        k = 1 + .55 * noise.noise(v.co * 1.7 + Vector((seed * 3.1, seed * 1.7, seed))); v.co = Vector((v.co.x * k * sc[0], v.co.y * k * sc[1], v.co.z * k * sc[2])) * r
    m.bm(bm, col, Matrix.Translation(c))
def slab(m, c, d, rot, seed, thick=.45, col=SNOW):
    """toit de neige : plaque biseautée"""
    m.box(c, (d[0], d[1], thick), col, rot, bev=thick * .35)

# --- cairn : pierres plates empilées, coiffées de neige
m = M(); r = random.Random(4); z = 0; w = 1.05
for i in range(8):
    h = .30 - i * .012; rock(m, (r.uniform(-.07, .07), r.uniform(-.07, .07), z + h * .45), 1, (STONE, STONE2, STONE3)[i % 3], i, (w * .78, w * .70, h * .72)); z += h * .86; w *= .84
rock(m, (0, 0, z + .02), 1, SNOW, 9, (w * .9, w * .85, .10)); m.done("Cairn")

# --- croix de sommet : poutres sombres, haubans, socle de pierres
m = M(); m.box((0, 0, 2.1), (.24, .24, 4.6), PLANK, bev=.03); m.box((0, 0, 3.25), (2.0, .22, .24), PLANK, bev=.03)
for s in (-1, 1): m.rod((0, 0, 3.1), (s * 1.6, 1.0, 0), .014, STEEL, 4); m.rod((0, 0, 3.1), (s * 1.6, -1.0, 0), .014, STEEL, 4)
m.box((0, 0, 4.44), (.30, .30, .12), SNOW, bev=.03); m.box((-.62, 0, 3.42), (.72, .26, .12), SNOW, bev=.03); m.box((.62, 0, 3.42), (.72, .26, .12), SNOW, bev=.03)
for i in range(9): a = i / 9 * math.tau; rock(m, (math.cos(a) * .55, math.sin(a) * .55, .08), .34, (STONE, STONE2, STONE3)[i % 3], i + 20)
m.done("Croix")

# --- table d'orientation : demi-cercle de pierre, plaque inclinée
m = M(); m.rod((0, 0, -.6), (0, 0, .95), .55, STONE, 8, .42); m.rod((0, 0, .95), (0, 0, 1.06), 1.05, STONE2, 12); m.rod((0, 0, 1.06), (0, 0, 1.10), .94, (.50, .30, .10), 12)
for i in range(6): a = .3 + i * .5; m.rod((math.cos(a) * .25, math.sin(a) * .25, 1.115), (math.cos(a) * .86, math.sin(a) * .86, 1.115), .018, DARK, 4)
for i in range(7): a = math.radians(200 + i * 23.3); m.box((math.cos(a) * 2.3, math.sin(a) * 2.3, .15), (.95, .34, .95), (STONE, STONE2)[i % 2], (0, 0, a + math.pi / 2), .05); m.box((math.cos(a) * 2.3, math.sin(a) * 2.3, .68), (.98, .40, .16), SNOW, (0, 0, a + math.pi / 2), .05)
m.done("Panorama")

# --- refuge de haute montagne : coque en pierre, toit à deux pans sous un mètre de neige, volets rouges
m = M(); m.box((0, 0, .9), (6.4, 4.8, 3.4), STONE, bev=.10, top=.96); m.poly([(-3.15, 2.55), (3.15, 2.55), (0, 4.75)], -2.32, 2.32, PLANK)
for s in (-1, 1): m.box((s * 1.72, 0, 3.92), (4.35, 5.9, .16), DARK, (0, s * .61, 0)); slab(m, (s * 1.76, 0, 4.24), (4.30, 6.0), (0, s * .61, 0), 1, .52)
m.box((0, 0, 5.25), (.9, 5.9, .42), SNOW, bev=.14); m.box((1.5, .9, 4.7), (.62, .62, 1.9), STONE3, bev=.04); m.box((1.5, .9, 5.72), (.74, .74, .2), SNOW, bev=.06)
m.box((0, -2.36, .85), (1.05, .16, 2.05), PLANK, bev=.03); m.box((0, -2.50, 2.02), (1.5, .55, .12), SNOW, bev=.04)
for x in (-1.95, 1.95):
    m.box((x, -2.38, 1.45), (.86, .10, .86), LAMP); [m.box((x + s * .66, -2.42, 1.45), (.42, .06, .92), RED) for s in (-1, 1)]; m.box((x, -2.42, 1.45), (.06, .06, .86), PLANK); m.box((x, -2.42, 1.45), (.86, .06, .06), PLANK)
m.box((0, -2.40, 3.55), (.62, .08, .62), LAMP); m.box((-2.4, -2.75, .28), (1.7, .42, .10), PLANK); m.box((-2.4, -2.75, .0), (1.5, .3, .5), PLANK)
for i in range(3):
    for j in range(5 - i): m.rod((3.35 + i * .0, -1.5 + j * .34 + i * .17, .22 + i * .30), (3.35 + .75, -1.5 + j * .34 + i * .17, .22 + i * .30), .16, (FUR2, OLD, PLANK)[(i + j) % 3], 7)
m.box((3.75, -.8, 1.12), (1.1, 2.0, .16), SNOW, bev=.05); m.done("Refuge")

# --- vieux chalet d'alpage à demi enseveli : madriers gris, toit de lauzes sous la neige
m = M(); 
for i in range(8): m.rod((-2.5, -1.9, i * .27), (2.5, -1.9, i * .27), .15, OLD, 6); m.rod((-2.5, 1.9, i * .27), (2.5, 1.9, i * .27), .15, OLD, 6); m.rod((-2.35, -2.1, i * .27 + .13), (-2.35, 2.1, i * .27 + .13), .15, PLANK, 6); m.rod((2.35, -2.1, i * .27 + .13), (2.35, 2.1, i * .27 + .13), .15, PLANK, 6)
m.box((0, 0, 1.0), (4.6, 3.7, 2.0), DARK); m.poly([(-2.45, 2.1), (2.45, 2.1), (0, 3.35)], -1.8, 1.8, OLD)
for s in (-1, 1): slab(m, (s * 1.42, 0, 2.95), (3.35, 4.9), (0, s * .47, 0), 2, .55)
m.box((.2, -2.06, .85), (.95, .10, 1.6), PLANK); m.box((-1.4, -2.06, 1.2), (.6, .08, .5), LAMP); rock(m, (2.6, .4, .1), 1.5, SNOW, 5, (1.1, 1.3, .75)); rock(m, (-2.7, .9, .0), 1.5, SNOW, 6, (1, 1.4, .6)); m.done("Alpage")

# --- igloo
m = M(); R = 1.75; r = random.Random(3)
for k in range(6):
    a0, a1 = k * math.pi / 13, (k + 1) * math.pi / 13; n = max(5, int(14 * math.cos((a0 + a1) / 2)))
    for i in range(n):
        t0 = (i + (k % 2) * .5) / n * math.tau; t = t0 + math.pi / n; am = (a0 + a1) / 2
        if k < 3 and abs((t + math.pi / 2 + math.pi) % math.tau - math.pi) < .42: continue
        m.box((math.cos(t) * R * math.cos(am), math.sin(t) * R * math.cos(am), R * math.sin(am) * 1.02), (2 * R * math.cos(am) * math.tan(math.pi / n) * .97, .34, R * (a1 - a0) * .95), SNOW if (i + k) % 3 else ICE2, (-am, 0, t - math.pi / 2), .04)
for i in range(7): a = i / 6 * math.pi; m.box((math.cos(a) * .66, -2.05, math.sin(a) * .78 + .05), (.36, 1.0, .30), SNOW if i % 2 else ICE2, (0, -a + math.pi / 2, 0), .04)
m.box((0, -1.2, .4), (.8, .3, .8), LAMP); m.done("Igloo")

# --- arche de glace bleue, assez large pour passer dessous à ski
def arch(name, w, h, cols, seed, thick, snow=True):
    m = M(); n = 13; r = random.Random(seed); P = []
    for i in range(n + 1):
        a = i / n * math.pi; P.append(Vector((-math.cos(a) * w, r.uniform(-.5, .5), max(-1.5, math.sin(a) ** .8 * h - (1.5 if i in (0, n) else 0)))))
    for i in range(n):
        c = (P[i] + P[i + 1]) / 2; k = 1 + .9 * abs(i - n / 2) / n * 2
        rock(m, c, 1, cols[(i * 2 + seed) % len(cols)], seed + i, (thick * k * .95, thick * k * .9, thick * k * 1.05))
        if snow and 2 < i < n - 3: rock(m, c + Vector((0, 0, thick * .85)), 1, SNOW, seed + i + 40, (thick * 1.1, thick * .95, thick * .34))
        if cols[0] == ICE and 1 < i < n - 2: m.rod(c + Vector((r.uniform(-.5, .5), r.uniform(-.7, .7), -thick * .6)), c + Vector((0, 0, -thick * r.uniform(1.5, 2.6))), .17, ICE2, 5, .01)
    m.done(name)
arch("ArcheGlace", 6.2, 7.2, [ICE, ICE2, (.25, .50, .72)], 3, 1.35); arch("ArcheRoche", 7.6, 8.8, [STONE, STONE2, STONE3], 11, 1.9)

# --- cristaux de glace : bouquet de colonnes pointues
m = M(); r = random.Random(8)
for i in range(13):
    a = r.uniform(0, math.tau); d = r.uniform(0, 2.4); h = (4.6 - d * 1.25) * r.uniform(.7, 1.15); b = Vector((math.cos(a) * d, math.sin(a) * d, -.4)); t = b + Vector((math.cos(a) * d * .35, math.sin(a) * d * .35, h)); q = .30 + .10 * h * .5
    mid_ = b.lerp(t, .74); m.rod(b, mid_, q, (ICE, ICE2, (.25, .50, .72))[i % 3], 6, q * .82); m.rod(mid_, t, q * .82, ICE2, 6, .02)
m.done("Cristaux")

# --- bouquetin et chamois : corps d'un seul tenant, cornes, pattes fines
def goat(name, big, pose):
    m = M(); s = 1.0 if big else .80; body = FUR if big else (.17, .11, .07); lt = FUR2; V_ = lambda x, y, z: Vector((x, y, z)) * s
    m.limb([(V_(0, .76, .92), .17 * s, .20 * s), (V_(0, .52, .92), .29 * s, .33 * s), (V_(0, .05, .88), .31 * s, .35 * s), (V_(0, -.42, .95), .31 * s, .38 * s), (V_(0, -.68, 1.10), .20 * s, .26 * s)], body, 8)
    hd = V_(0, -1.02, 1.48) if pose == 0 else (V_(0, -1.18, .72) if pose == 1 else V_(.42, -.86, 1.48))
    nb = V_(0, -.56, 1.16); m.limb([(nb, .21 * s, .27 * s), (nb.lerp(hd, .55), .16 * s, .19 * s), (hd, .10 * s, .12 * s)], body, 7)
    f = Vector((0, -1, -.35)).normalized() if pose == 0 else (Vector((0, -.45, -1)).normalized() if pose == 1 else Vector((.9, -.4, -.25)).normalized()); sd = Vector((-f.y, f.x, 0)).normalized(); up = sd.cross(f) * -1; up = up if up.z > 0 else -up
    m.limb([(hd - f * .08 * s, .10 * s, .12 * s), (hd + f * .10 * s, .105 * s, .115 * s), (hd + f * .34 * s, .055 * s, .06 * s)], lt if big else (.55, .45, .33), 7)
    for k in (-1, 1):
        b = hd + up * .10 * s + sd * k * .06 * s; m.rod(hd + up * .06 * s + sd * k * .08 * s, hd + up * .10 * s + sd * k * .24 * s, .035 * s, body, 4, .01)
        if big: pts = [b + up * (.46 * math.sin(t * 2.5)) * s - f * (.42 * (1 - math.cos(t * 2.5))) * s + sd * k * .14 * t * s for t in (0, .2, .4, .6, .8, 1)]; m.limb([(p, (.065 - .045 * i / 5) * s, (.085 - .060 * i / 5) * s) for i, p in enumerate(pts)], HORN, 5)
        else: m.rod(b, b + up * .24 * s, .020 * s, HORN, 5, .015 * s); m.rod(b + up * .24 * s, b + up * .22 * s - f * .09 * s, .015 * s, HORN, 5, .004)
        for y, o in ((-.42, 0), (.50, .06)): m.limb([(V_(k * .13, y, .86), .12 * s, .16 * s), (V_(k * .14, y + o, .44), .055 * s, .065 * s), (V_(k * .14, y + o * .3, .04), .045 * s, .05 * s)], body if y > 0 else (.12, .08, .06), 6); m.box(V_(k * .14, y + o * .3 - .02, .03), (.09 * s, .12 * s, .10 * s), HORN)
    m.rod(V_(0, .78, 1.08), V_(0, .92, .98), .04 * s, HORN, 5, .015); m.done(name)
for i in range(3): goat("Bouquetin_%d" % i, True, i)
for i in range(2): goat("Chamois_%d" % i, False, i)

# --- renard roux assis, lièvre blanc
m = M(); RX = (.55, .17, .035); m.limb([((0, .18, .05), .17, .17), ((0, .10, .28), .16, .17), ((0, -.02, .50), .10, .11), ((0, -.05, .62), .07, .08)], RX, 7); m.limb([((0, .02, .66), .10, .09), ((0, -.12, .67), .09, .08), ((0, -.30, .62), .022, .022)], RX, 7); m.limb([((0, -.10, .60), .06, .04), ((0, -.29, .60), .015, .015)], WHITE, 5); m.limb([((0, -.10, .22), .07, .06), ((0, -.10, .45), .06, .05)], WHITE, 6)
for k in (-1, 1): m.rod((k * .06, 0, .72), (k * .08, .01, .87), .045, DARK, 4, .004); m.rod((k * .06, -.12, .30), (k * .06, -.14, .0), .032, DARK, 5)
m.limb([((0, .28, .06), .05, .05), ((.22, .34, .09), .09, .09), ((.40, .14, .10), .08, .08), ((.42, -.06, .09), .02, .02)], RX, 6, Vector((0, 0, 1))); m.done("Renard")
m = M(); m.limb([((0, .20, .12), .08, .09), ((0, .08, .17), .13, .15), ((0, -.10, .19), .10, .12), ((0, -.20, .28), .07, .08)], WHITE, 7); m.ball((0, -.24, .33), .085, WHITE); m.ball((0, .27, .16), .05, WHITE)
for k in (-1, 1): m.rod((k * .03, -.20, .38), (k * .06, -.13, .54), .030, WHITE, 5, .012); m.box((k * .062, -.125, .54), (.03, .03, .05), DARK); m.box((k * .07, -.16, .03), (.05, .16, .06), WHITE)
m.done("Lievre")

# --- dameuse rouge garée, lame levée, gyrophare
m = M(); 
for s in (-1, 1):
    m.poly([(-2.1, .25), (-1.7, .02), (1.9, .02), (2.35, .35), (2.15, .85), (-1.9, .85)], -.55, .55, DARK) if False else None
    m.box((s * 1.35, 0, .48), (1.05, 4.7, .78), DARK, bev=.22); [m.box((s * 1.35, -2.1 + i * .47, .90), (1.10, .10, .10), STEEL) for i in range(10)]; [m.rod((s * 1.90, -1.6 + i * .8, .45), (s * 1.80, -1.6 + i * .8, .45), .30, STEEL, 8) for i in range(5)]
m.box((0, .35, 1.25), (2.5, 3.8, .75), RED, bev=.12); m.box((0, -.55, 2.25), (2.1, 1.9, 1.35), RED, bev=.16, top=.88); m.box((0, -.72, 2.35), (2.13, 1.75, .85), GLASS, bev=.10, top=.90); m.box((0, -.55, 2.98), (2.0, 1.85, .14), SNOW, bev=.05); m.rod((.6, -.2, 3.0), (.6, -.2, 3.22), .10, LAMP, 8)
m.box((0, 1.45, 1.75), (2.2, 1.5, .4), DARK, bev=.06); m.box((0, -3.05, .95), (4.9, .22, 1.15), STEEL, (.22, 0, 0), .05); [m.box((s * 2.4, -3.3, .95), (.18, .75, 1.05), STEEL, bev=.04) for s in (-1, 1)]; [m.rod((s * .8, -1.6, .7), (s * .8, -3.0, .85), .10, STEEL) for s in (-1, 1)]
m.box((0, 2.9, .45), (4.6, .9, .45), DARK, bev=.10); [m.box((s * .75, -1.55, 1.35), (.34, .08, .22), LAMP) for s in (-1, 1)]; m.done("Dameuse")

# --- vieux télésiège abandonné : pylône penché en treillis, poulie rouillée, siège à une place
RUST = (.28, .10, .045); m = M(); B = [Vector((x, y, -.5)) for x in (-.9, .9) for y in (-.9, .9)]; T = [Vector((x * .32 + 1.1, y * .32, 8.4)) for x in (-.9, .9) for y in (-.9, .9)]
for b, t in zip(B, T): m.rod(b, t, .06, RUST, 5)
for k in range(6):
    u, v = k / 6, (k + 1) / 6
    for i, j in ((0, 1), (1, 3), (3, 2), (2, 0)): m.rod(B[i].lerp(T[i], u), B[j].lerp(T[j], v), .032, RUST, 4); m.rod(B[i].lerp(T[i], v), B[j].lerp(T[j], v), .032, RUST, 4)
m.box((1.1, 0, 8.5), (4.2, .24, .26), RUST, (0, .10, 0), .04); m.rod((-.7, -.25, 8.45), (-.7, .25, 8.45), .42, RUST, 10); m.rod((2.95, -.2, 8.1), (2.95, .2, 8.1), .42, RUST, 10)
m.rod((2.95, 0, 8.0), (2.95, .1, 6.1), .04, RUST, 5); m.box((2.95, -.05, 5.95), (.62, .5, .08), OLD); m.box((2.95, .22, 6.25), (.62, .07, .5), OLD); m.box((1.1, 0, 8.72), (4.0, .34, .16), SNOW, (0, .10, 0), .05); m.done("VieuxPylone")

# --- étoile à ramasser, à facettes
m = M()
P = [(math.sin(i * math.pi / 5) * (.40 if i % 2 == 0 else .17), math.cos(i * math.pi / 5) * (.40 if i % 2 == 0 else .17)) for i in range(10)]
for i in range(10):
    a, b = P[i], P[(i + 1) % 10]; c = GOLD if i % 2 else (.98, .66, .14)
    for y in (-.11, .11): m.p.append((Vector((0, y, 0)), Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1])), c)) if y > 0 else m.p.append((Vector((0, y, 0)), Vector((b[0], 0, b[1])), Vector((a[0], 0, a[1])), c))
m.done("Etoile")

# --- feu de camp entre deux bancs de rondins ; tipi de toile
m = M(); [m.rod((math.cos(a) * .5, math.sin(a) * .5, .02), (math.cos(a) * -.06, math.sin(a) * -.06, .52), .07, OLD, 6) for a in [i / 6 * math.tau for i in range(6)]]; m.rod((0, 0, .15), (0, 0, .75), .22, LAMP, 5, .01); m.rod((.10, .05, .15), (.16, .08, .55), .13, LAMP, 5, .01)
for i in range(9): a = i / 9 * math.tau; rock(m, (math.cos(a) * .78, math.sin(a) * .78, .06), .19, STONE2, i)
for s in (-1, 1): m.rod((s * 1.9, -.9, .30), (s * 1.9, .9, .30), .22, PLANK, 7); m.box((s * 1.9, .1, .54), (.34, 1.5, .10), SNOW, bev=.03)
m.done("Feu")
m = M(); n = 9; m.rod((0, 0, -.2), (0, 0, 4.3), 2.35, (.72, .62, .46), n, .20)
for i in range(n): a = (i + .5) / n * math.tau; m.rod((math.cos(a) * .22, math.sin(a) * .22, 4.1), (math.cos(a + 2.6) * .42, math.sin(a + 2.6) * .42, 5.0), .04, PLANK, 5)
m.rod((0, 0, 1.25), (0, 0, 1.62), 1.62, KEY, n, 1.44); m.poly([(-.55, 0), (.55, 0), (0, 2.1)], -2.36, -1.5, DARK); m.rod((0, 0, -.15), (0, 0, .35), 2.75, SNOW, n, 2.1); m.done("Tipi")

# --- yéti assis, mi-neige mi-fourrure : le secret du domaine
m = M(); W2 = (.70, .76, .84); m.limb([((0, .1, .0), 1.35, 1.10), ((0, .05, .9), 1.30, 1.05), ((0, -.05, 1.9), 1.05, .85), ((0, -.1, 2.55), .62, .55)], W2, 9); m.ball((0, -.32, 3.0), .72, SNOW, 2, (1, .92, 1.05)); m.box((0, -.92, 2.92), (.86, .20, .62), (.30, .38, .50), bev=.12)
for k in (-1, 1): m.limb([((k * .98, -.05, 2.1), .38, .36), ((k * 1.42, -.45, 1.25), .32, .30), ((k * 1.0, -1.15, .62), .28, .27), ((k * .75, -1.45, .55), .30, .22)], SNOW, 7); m.limb([((k * .62, -.6, .42), .50, .44), ((k * .85, -1.5, .40), .40, .36), ((k * .95, -2.0, .32), .42, .30)], SNOW, 7); m.box((k * .95, -2.32, .42), (.62, .16, .66), (.30, .38, .50), bev=.10); m.ball((k * .20, -1.03, 3.02), .085, DARK); m.rod((k * .30, -.95, 3.24), (k * .10, -1.02, 3.16), .05, SNOW, 5)
m.box((0, -1.03, 2.74), (.34, .05, .07), DARK); m.done("Yeti")

# --- montgolfière (vue de loin) et parapente
m = M(); rg = [(0, .0, 1.0), (1.6, .30, 1.0), (4.2, .72, 0), (7.4, .98, 1), (10.4, 1.0, 0), (13.0, .80, 1), (14.6, .46, 0), (15.2, .02, 1)]; n = 12; R = 6.4; H = lambda z: z + 4.4
for (z0, r0, _), (z1, r1, _) in zip(rg, rg[1:]):
    for i in range(n):
        a, b = i / n * math.tau, (i + 1) / n * math.tau; c = KEY if i % 3 else (.86, .74, .52); q = [Vector((math.cos(t) * rr * R, math.sin(t) * rr * R, H(zz))) for t, rr, zz in ((a, max(r0, .22), z0), (b, max(r0, .22), z0), (b, max(r1, .03), z1), (a, max(r1, .03), z1))]
        m.p.append((q[0], q[1], q[2], c)); m.p.append((q[0], q[2], q[3], c))
m.box((0, 0, .6), (1.7, 1.7, 1.25), FUR2, bev=.10); [m.rod((sx * .75, sy * .75, 1.2), (sx * 1.0, sy * 1.0, 4.4), .03, DARK, 4) for sx in (-1, 1) for sy in (-1, 1)]; m.rod((0, 0, 2.4), (0, 0, 3.6), .22, LAMP, 6, .02); m.done("Montgolfiere")
m = M(); n = 11; S_ = 5.2
def wing(u, t): a = (u - .5) * 2.1; return Vector((math.sin(a) * S_, (t - .35) * 2.6 * (1 - .55 * abs(u - .5) * 1.4), math.cos(a) * S_ * .72 + 2.6 + (.18 if t < .4 else 0)))
for i in range(n):
    for t0, t1 in ((0, .4), (.4, 1)):
        q = [wing(i / n, t0), wing((i + 1) / n, t0), wing((i + 1) / n, t1), wing(i / n, t1)]; c = KEY if i in (0, 1, 5, 9, 10) else WHITE
        for tr in ((q[0], q[1], q[2]), (q[0], q[2], q[3])): m.p.append((*tr, c)); m.p.append((tr[0], tr[2], tr[1], tuple(k * .7 for k in c) if c != KEY else KEY))
[m.rod(wing(i / 5, .3), (.18 * (1 if i > 2 else -1), 0, .35), .012, DARK, 3) for i in range(6)]
m.limb([((0, .15, .0), .20, .22), ((0, -.05, -.25), .24, .24), ((0, -.55, -.42), .18, .12), ((0, -1.0, -.45), .12, .10)], KEY, 6); m.ball((0, .05, .28), .15, WHITE); m.done("Parapente")

# --- aigle en vol plané
m = M(); BR = (.10, .06, .035); m.limb([((0, .55, 0), .03, .02), ((0, .28, 0), .14, .10), ((0, -.10, .02), .16, .14), ((0, -.36, .05), .08, .08)], BR, 6); m.limb([((0, -.34, .06), .08, .08), ((0, -.50, .04), .05, .05), ((0, -.58, .01), .012, .012)], (.42, .25, .09), 6)
for k in (-1, 1):
    L = [Vector((k * .10, -.18, .05)), Vector((k * .62, -.30, .16)), Vector((k * 1.22, -.10, .24)), Vector((k * 1.12, .16, .22)), Vector((k * .60, .18, .13)), Vector((k * .10, .22, .03))]
    for i in range(1, 5):
        for tr in ((L[0], L[i], L[i + 1]), (L[0], L[i + 1], L[i])): m.p.append((*tr, BR if i % 2 else (.16, .10, .055)))
    for i in range(4): t = Vector((k * (1.16 + i * .015), -.08 + i * .075, .235)); m.box(t + Vector((k * .13, .02 * i, .02)), (.30, .045, .015), DARK, (0, -k * .15, k * (.1 - i * .12)))
m.poly([(-.10, 0), (.10, 0), (.02, .02), (-.02, .02)], .30, .82, BR); m.done("Aigle")

# --- panneau de lieu : deux planches sur un poteau (le nom est écrit par le jeu)
m = M(); m.box((0, 0, 1.0), (.16, .16, 2.9), PLANK, bev=.02); m.box((0, -.10, 2.0), (1.9, .08, .46), FUR2, bev=.03); m.box((0, 0, 2.50), (.26, .26, .12), SNOW, bev=.03); m.box((0, -.08, 2.26), (1.9, .16, .08), SNOW, bev=.02); m.done("Panneau")

# gare de téléphérique : deux quais ouverts sur le vide, socle de béton, bois et grand vitrage ; câbles à 8 m, écartés de 5 m de part et d'autre
CON = (.42, .43, .45); m = M(); m.box((0, -1.5, -2.4), (17.4, 16.0, 9.4), CON, bev=.12); m.box((0, -9.6, 1.9), (18.0, .5, .9), KEY)
m.box((0, 6.2, 6.7), (17.4, .6, 9.0), PLANK); m.box((0, -8.9, 5.9), (1.2, 1.4, 7.4), CON, bev=.08)
for s in (-1, 1):
    m.box((s * 8.45, -1.5, 3.7), (.5, 15.6, 2.9), PLANK); m.box((s * 8.45, -1.5, 7.2), (.30, 15.4, 4.2), GLASS)
    for y in (-9.0, -5.2, -1.4, 2.4, 6.0): m.box((s * 8.45, y, 6.6), (.62, .34, 8.8), CON)
    m.box((s * 5.0, -8.6, 9.0), (.6, 2.6, .5), DARK); m.rod((s * 5.0, -8.6, 8.35), (s * 5.0, -8.6, 8.8), .34, STEEL, 10); m.box((s * 2.2, -3.5, 2.95), (.10, 10.0, 1.1), STEEL)
m.poly([(-9.6, 10.6), (9.6, 12.6), (9.6, 13.5), (-9.6, 11.5)], -12.2, 7.4, KEY); m.poly([(-9.75, 11.45), (9.75, 13.45), (9.75, 14.0), (-9.75, 12.0)], -12.35, 7.55, SNOW)
m.poly([(-8.6, 10.2), (8.6, 10.2), (8.6, 12.7), (-8.6, 10.9)], 5.9, 6.4, PLANK); m.box((0, 6.55, 3.4), (2.4, .12, 2.6), DARK); m.box((-5.2, 6.55, 6.0), (3.6, .12, 2.6), GLASS); m.box((5.2, 6.55, 6.0), (3.6, .12, 2.6), GLASS)
# passerelle au-dessus du vide
m.box((11.8, -6.5, 2.2), (6.6, 2.4, .22), STEEL, bev=.03)
for y in (-7.65, -5.35): m.rod((8.8, y, 3.35), (15.0, y, 3.35), .045, STEEL, 5); [m.rod((x, y, 2.3), (x, y, 3.35), .035, STEEL, 4) for x in (9.0, 10.5, 12.0, 13.5, 15.0)]
m.rod((15.0, -7.65, 3.35), (15.0, -5.35, 3.35), .045, STEEL, 5); m.rod((8.6, -6.5, -1.6), (13.6, -6.5, 2.1), .12, STEEL, 6); m.done("GareTram")
# tour de l'horloge (Arc 1950) et chapelle de hameau
m = M(); m.box((0, 0, 4.2), (3.4, 3.4, 9.6), (.62, .50, .36), bev=.12, top=.94); m.box((0, 0, .4), (3.7, 3.7, 1.6), STONE, bev=.12); m.box((0, 0, 10.2), (3.9, 3.9, 2.6), PLANK, bev=.08)
for a in range(4):
    c, s = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2); m.rod((c * 1.9, s * 1.9, 10.2), (c * 2.03, s * 2.03, 10.2), 1.0, SNOW, 16); q = Vector((c * 2.06, s * 2.06, 10.2)); t = Vector((-s, c, 0)); m.rod(q, q + t * .55 + Vector((0, 0, .30)), .05, DARK, 4); m.rod(q, q + Vector((0, 0, .82)) - t * .1, .04, DARK, 4); m.box((c * 1.66, s * 1.66, 6.2), (.14 if c else .7, .14 if s else .7, 1.5), (1.0, .62, .22))
m.rod((0, 0, 11.4), (0, 0, 16.6), 3.05, DARK, 4, .05); m.rod((0, 0, 12.4), (0, 0, 16.9), 2.35, SNOW, 4, .05); m.rod((0, 0, 16.6), (0, 0, 18.0), .05, STEEL, 4); m.done("Horloge")
m = M(); m.box((0, .6, 1.4), (4.2, 6.4, 4.4), (.66, .62, .55), bev=.08); m.poly([(-2.5, 3.5), (2.5, 3.5), (0, 6.2)], -2.8, 4.0, DARK); m.poly([(-2.7, 3.55), (-2.35, 3.45), (0, 5.95), (2.35, 3.45), (2.7, 3.55), (0, 6.65)], -3.0, 4.2, SNOW); m.box((0, -3.0, 3.4), (1.8, 1.8, 8.4), (.66, .62, .55), bev=.06); m.rod((0, -3.0, 7.4), (0, -3.0, 11.4), 1.42, DARK, 4, .04); m.rod((0, -3.0, 8.3), (0, -3.0, 11.5), 1.08, SNOW, 4, .04)
m.box((0, -3.0, 11.9), (.09, .09, 1.1), STEEL); m.box((0, -3.0, 12.05), (.62, .09, .09), STEEL); m.box((0, -3.93, .9), (.95, .08, 1.9), PLANK); [m.box((s * 2.12, y, 1.9), (.08, .6, 1.5), (1.0, .62, .22)) for s in (-1, 1) for y in (-.4, 1.8)]; m.done("Chapelle")

bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=sys.argv[-1], export_format='GLB', use_selection=True, export_yup=True, export_vertex_color='ACTIVE', export_animations=False)
