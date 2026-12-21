"""Taille la veste, les manches et le pantalon en grandes facettes (même « pinceau » que les sapins et les rochers).
Usage : python (avec bpy) facet_skier.py human_source.glb models/human.glb     — à lancer après make_outfit.py"""
import bpy, json, struct, sys, numpy as np
from mathutils.kdtree import KDTree
KEEP = {"base.001": .20, "base.002": .24, "base.003": .24}        # veste, manches, pantalon : part des faces gardées
b = open(sys.argv[-2], 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; j = json.loads(b[20:20 + n]); raw = b[28 + n:]
DT = {5126: '<f4', 5123: '<u2', 5121: 'u1', 5125: '<u4'}; NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
def get(i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]; o = v.get('byteOffset', 0) + a.get('byteOffset', 0); k = NC[a['type']]; t = np.dtype(DT[a['componentType']]); st = v.get('byteStride', 0)
    if st and st != k * t.itemsize: return np.stack([np.frombuffer(raw, t, k, o + q * st) for q in range(a['count'])])
    return np.frombuffer(raw, t, a['count'] * k, o).reshape(-1, k)
new = {}
for m in j['meshes']:
    if m['name'] not in KEEP: continue
    p = m['primitives'][0]; P = get(p['attributes']['POSITION']); I = get(p['indices']).ravel().astype(int)
    U, inv = np.unique(np.round(P, 5), axis=0, return_inverse=True); inv = inv.ravel(); first = np.full(len(U), -1); first[inv[::-1]] = np.arange(len(P))[::-1]
    me = bpy.data.meshes.new("t"); T = inv[I].reshape(-1, 3); T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])]; me.from_pydata(U.tolist(), [], T.tolist()); o = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True)
    d = o.modifiers.new("d", 'DECIMATE'); d.ratio = KEEP[m['name']]; d.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
    kd = KDTree(len(U)); [kd.insert(q, i) for i, q in enumerate(U)]; kd.balance()
    V = np.array([v.co for v in o.data.vertices]); near = np.array([kd.find(q)[1] for q in V]); F = np.array([f.vertices for f in o.data.polygons]); bpy.data.objects.remove(o)
    c = first[near[F.ravel()]]; Q = V[F.ravel()].astype('<f4'); nr = np.cross(Q[1::3] - Q[::3], Q[2::3] - Q[::3]); nr /= np.maximum(1e-9, np.linalg.norm(nr, axis=1))[:, None]
    for k, i in p['attributes'].items():
        if k not in new.get('done', ()): new[i] = Q if k == 'POSITION' else np.repeat(nr, 3, 0).astype('<f4') if k == 'NORMAL' else get(i)[c]
    new[p['indices']] = np.arange(len(c), dtype='<u4')[:, None]; print(m['name'], len(I) // 3, '->', len(F))
out = b''; views = []
def put(x, target=None):
    global out
    out += b'\0' * (-len(out) % 4); views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': len(x), **({'target': target} if target else {})}); out += x; return len(views) - 1
idx = {p['indices'] for m in j['meshes'] for p in m['primitives']}
for i, a in enumerate(j['accessors']):
    x = new[i] if i in new else get(i)
    if i in new:
        a['count'] = len(x)
        if i in idx: a['componentType'] = 5125
        if 'min' in a: a['min'], a['max'] = x.min(0).tolist(), x.max(0).tolist()
    a['bufferView'] = put(np.ascontiguousarray(x).tobytes(), 34963 if i in idx else None); a.pop('byteOffset', None)
for im in j.get('images', []):
    if 'bufferView' in im: v = j['bufferViews'][im['bufferView']]; o = v.get('byteOffset', 0); im['bufferView'] = put(raw[o:o + v['byteLength']])
j['bufferViews'] = views; out += b'\0' * (-len(out) % 4); j['buffers'] = [{'byteLength': len(out)}]
s = json.dumps(j, separators=(',', ':')).encode(); s += b' ' * (-len(s) % 4)
open(sys.argv[-1], 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(s) + len(out)) + struct.pack('<II', len(s), 0x4E4F534A) + s + struct.pack('<II', len(out), 0x004E4942) + out)
