import bpy, bmesh, json, math, os, sys, time, numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.bvhtree import BVHTree
T=__import__('os').environ['TENUE']+'/'      # dossier de travail (voir fabrique.sh)
smooth=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((np.asarray(x,float)-a)/(b-a),0,1))
def coords(o): P=np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('co',P); return P.reshape(-1,3)
def setc(o,P): o.data.vertices.foreach_set('co',np.asarray(P,float).ravel()); o.data.update()
def norms(o): o.data.update(); N=np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('normal',N); return N.reshape(-1,3)
def edges(o): E=np.empty(len(o.data.edges)*2,int); o.data.edges.foreach_get('vertices',E); return E.reshape(-1,2)
def mesh(name,V,F):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(map(float,v)) for v in V],[],[tuple(map(int,f)) for f in F]); me.update(); o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); return o
def only(o): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
def mod(o,kind,**k):
    m=o.modifiers.new('m',kind)
    for a,b in k.items(): setattr(m,a,b)
    only(o); bpy.ops.object.modifier_apply(modifier=m.name); return o
def lap(o,P,it,lam=.5,mask=None):
    E=edges(o); I=np.r_[E[:,0],E[:,1]]; Jx=np.r_[E[:,1],E[:,0]]; n=np.maximum(np.bincount(I,minlength=len(P)),1)[:,None]; m=1 if mask is None else mask[:,None]
    for _ in range(it): P=P+(np.stack([np.bincount(I,P[Jx,k],len(P)) for k in range(3)],1)/n-P)*lam*m
    return P
def tubes(name,cen,ax,R,n=40):
    """tube : centres (m,3), repères ax (m,2,3), rayons R(m,n)"""
    a=np.arange(n)*2*math.pi/n; V=(cen[:,None]+R[:,:,None]*(np.cos(a)[None,:,None]*ax[:,None,0]+np.sin(a)[None,:,None]*ax[:,None,1])).reshape(-1,3); m=len(cen)
    F=[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i) for j in range(m-1) for i in range(n)]+[tuple(range(n))[::-1],tuple((m-1)*n+i for i in range(n))]
    o=mesh(name,V,F); bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(o.data); bm.free(); return o
def bisect(o,co,no,sel=None):
    bm=bmesh.new(); bm.from_mesh(o.data); fs=[f for f in bm.faces if sel is None or sel(f.calc_center_median())]; es={e for f in fs for e in f.edges}; vs={v for f in fs for v in f.verts}
    bmesh.ops.bisect_plane(bm,geom=fs+list(es)+list(vs),plane_co=co,plane_no=no,clear_outer=True,dist=1e-5); bm.to_mesh(o.data); bm.free()
def islands(o):
    bm=bmesh.new(); bm.from_mesh(o.data); seen=set(); L=[]
    for v in bm.verts:
        if v in seen: continue
        st=[v]; seen.add(v); c=[]
        while st:
            a=st.pop(); c.append(a)
            for e in a.link_edges:
                b=e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        L.append(c)
    big=max(map(len,L)); bmesh.ops.delete(bm,geom=[v for c in L if len(c)<big for v in c],context='VERTS'); bm.to_mesh(o.data); bm.free()
bpy.ops.wm.open_mainfile(filepath=T+'corps.blend')
human=bpy.data.objects['Human']; rig=next(o for o in bpy.data.objects if o.type=='ARMATURE'); B={b.name:(np.array(b.head_local),np.array(b.tail_local)) for b in rig.data.bones}
for m in list(human.modifiers): human.modifiers.remove(m)
HP=coords(human); J=json.load(open(T+'pose.json')); names=J['names']; STEPS=[np.array(s).reshape(-1,3,4) for s in J['steps']]
_ix={g.index:names.index(g.name) for g in human.vertex_groups if g.name in names}; HW=np.zeros((len(HP),len(names)))
for v in human.data.vertices:
    for g in v.groups:
        if g.group in _ix: HW[v.index,_ix[g.group]]=g.weight
HW/=np.maximum(HW.sum(1,keepdims=True),1e-9)
g2=lambda P:np.stack([P[:,0],P[:,2],-P[:,1]],1); b2=lambda P:np.stack([P[:,0],-P[:,2],P[:,1]],1)
def lbs(P,W,s): M=np.einsum('vb,bij->vij',W,STEPS[s]); return b2(np.einsum('vij,vj->vi',M,np.c_[g2(P),np.ones(len(P))]))
def unlbs(Q,W,s): M=np.einsum('vb,bij->vij',W,STEPS[s]); return b2(np.linalg.solve(M[:,:,:3],(g2(Q)-M[:,:,3])[:,:,None])[:,:,0])
def weights(P,o,it,no=()):
    keep=np.array([not any(k in n for k in no) for n in names]); R=HW*keep; ok=R.sum(1)>.3; id_=np.where(ok)[0]; kd=KDTree(len(id_)); [kd.insert(HP[i],i) for i in id_]; kd.balance(); W=np.zeros((len(P),len(names)))
    for v,p in enumerate(P):
        for co,i,d in kd.find_n(p,10): W[v]+=R[i]/(d+.006)
    W/=W.sum(1,keepdims=True); E=edges(o); I=np.r_[E[:,0],E[:,1]]; Jx=np.r_[E[:,1],E[:,0]]; n=np.maximum(np.bincount(I,minlength=len(P)),1)[:,None]
    for _ in range(it): W=.5*W+.5*np.stack([np.bincount(I,W[Jx,k],len(P)) if W[:,k].any() else np.zeros(len(P)) for k in range(W.shape[1])],1)/n
    return W
def collider(P,W,faces,extra=()):
    o=mesh('Corps',lbs(P,W,0),faces); keyed(o,P,W); o.modifiers.new('c','COLLISION'); o.collision.thickness_outer=.004; o.collision.cloth_friction=8; return o
def keyed(o,P,W,F0=1,DF=6):
    o.shape_key_add(name='Basis'); 
    for s in range(1,9):
        k=o.shape_key_add(name='s%d'%s); k.data.foreach_set('co',lbs(P,W,s).ravel())
        for f,v in ((F0+(s-1)*DF,0),(F0+s*DF,1),(F0+(s+1)*DF,0 if s<8 else 1)): k.value=v; k.keyframe_insert('value',frame=f)
    for fc in fcurves(o.data.shape_keys):
        for kp in fc.keyframe_points: kp.interpolation='LINEAR'
def fcurves(id_):
    a=id_.animation_data.action
    try: return list(a.fcurves)
    except AttributeError: return [f for l in a.layers for s in l.strips for b in s.channelbags for f in b.fcurves]
def simulate(o,pin,frames,**k):
    g=o.vertex_groups.new(name='pin')
    for i in np.where(pin>.01)[0]: g.add([int(i)],float(pin[i]),'REPLACE')
    m=o.modifiers.new('Cloth','CLOTH'); s=m.settings; s.vertex_group_mass='pin'
    for a,b in dict(quality=8,mass=.25,tension_stiffness=30,compression_stiffness=30,shear_stiffness=12,bending_stiffness=1.2,tension_damping=8,compression_damping=8,shear_damping=8,bending_damping=.8,air_damping=2).items(): setattr(s,a,k.get(a,b))
    if 'shrink' in k: s.shrink_min=k['shrink']
    c=m.collision_settings; c.collision_quality=3; c.distance_min=.004; c.use_self_collision=k.get('selfc',True); c.self_distance_min=.004; m.point_cache.frame_end=frames; sc=bpy.context.scene; sc.frame_start=1; sc.frame_end=frames; t=time.time()
    for f in range(1,frames+1): sc.frame_set(f)
    e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); Q=np.empty(len(e.data.vertices)*3); e.data.vertices.foreach_get('co',Q); print('SIMU',o.name,len(Q)//3,'sommets',round(time.time()-t),'s',flush=True); return Q.reshape(-1,3)
def quad(o,n): only(o); bpy.ops.object.quadriflow_remesh(mode='FACES',target_faces=n,use_preserve_boundary=False,use_mesh_symmetry=False,seed=1); return o
def render(objs,out,views,res=700):
    """rendu d'argile pour juger les plis"""
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=12; sc.cycles.use_denoising=False; sc.render.resolution_x=res; sc.render.resolution_y=int(res*1.15); sc.world=bpy.data.worlds.new('w'); sc.world.use_nodes=True; sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.5,.6,.8,1); sc.world.node_tree.nodes['Background'].inputs[1].default_value=.35
    L=bpy.data.objects.new('L',bpy.data.lights.new('L','SUN')); L.data.energy=3.2; L.rotation_euler=(.8,0,2.6); bpy.context.collection.objects.link(L)
    for o in bpy.data.objects:
        if o.type=='MESH': o.hide_render=o not in objs
    c=bpy.data.objects.new('C',bpy.data.cameras.new('C')); bpy.context.collection.objects.link(c); sc.camera=c; c.data.lens=70
    for i,(p,l) in enumerate(views):
        c.location=p; c.rotation_euler=(Vector(l)-Vector(p)).to_track_quat('-Z','Y').to_euler(); sc.render.filepath=out+'_%d.png'%i; bpy.ops.render.render(write_still=True)

faces=[tuple(p.vertices) for p in human.data.polygons]
def dressed():
    """corps épaissi : polaire sous la veste, chaussures de ski sous le pantalon"""
    o=mesh('ep',HP,faces); P=lap(o,HP,3,mask=(HP[:,2]<1.6).astype(float)); setc(o,P); Nn=norms(o); idx=lambda *k:HW[:,[i for i,n in enumerate(names) if any(q in n for q in k)]].sum(1)
    e=.013*idx('spine','clavicle','upperarm')+.007*idx('lowerarm')+.008*idx('pelvis','thigh')+.004*idx('calf'); P=P+Nn*e[:,None]
    for s,g in (('l',1),('r',-1)):
        a,b=B['calf_'+s]; sel=(P[:,0]*g>0)&(P[:,2]<.46); c=a+(b-a)*((P[:,2]-a[2])/(b[2]-a[2]))[:,None]; d=P-c; d[:,2]=0; r=np.linalg.norm(d,axis=1); want=np.maximum(r,.079*smooth(.44,.34,P[:,2])); foot=P[:,2]<.09
        P=np.where((sel&~foot)[:,None],P+d/np.maximum(r,1e-6)[:,None]*(want-r)[:,None],P)
    bpy.data.objects.remove(o); return P
def save(o,nm,P0,W,Q): np.savez(T+nm+'.npz',P0=P0,W=W,Q=Q,F=np.array([list(p.vertices)+([-1] if len(p.vertices)==3 else []) for p in o.data.polygons if len(p.vertices)<=4]))
def show(items,out,views,res=700):
    L=[]
    for Q,F,sub in items:
        o=mesh('vu',Q,[[i for i in f if i>=0] for f in F])
        if sub: mod(o,'SUBSURF',levels=1,render_levels=1)
        [setattr(p,'use_smooth',True) for p in o.data.polygons]; L.append(o)
    render(L,out,views,res)
VIEWS=[((1.7,2.9,2.0),(0,-.1,1.0)),((-1.2,-3.2,1.5),(0,-.1,1.0)),((3.3,-.3,1.4),(0,-.1,1.0)),((-1.6,2.9,1.6),(0,-.1,1.0))]

def outside(o,P,D,gap,it=6):
    """le tissu part partout à au moins gap du corps"""
    c=mesh('tmp',D,faces); bv=BVHTree.FromObject(c,bpy.context.evaluated_depsgraph_get()); bpy.data.objects.remove(c)
    for k in range(it):
        for i,p in enumerate(P):
            co,n,_,d=bv.find_nearest(Vector(p))
            s=(Vector(p)-co).dot(n)
            if s<gap: P[i]=np.array(co+n*(gap+.001)) if s<0 else p+np.array(n)*(gap+.001-s)
        if k<it-1: P=lap(o,P,1,.4)
    return P

def clean(o,d=.0065):
    """bord franc après la coupe : plus de petits triangles"""
    bm=bmesh.new(); bm.from_mesh(o.data); vs={v for e in bm.edges if e.is_boundary for v in e.verts}; ring=vs|{e.other_vert(v) for v in vs for e in v.link_edges}; bmesh.ops.remove_doubles(bm,verts=list(ring),dist=d); bmesh.ops.dissolve_degenerate(bm,edges=bm.edges,dist=1e-4); bm.to_mesh(o.data); bm.free()
def static(P,F,nm='obstacle'):
    o=mesh(nm,P,[[i for i in f if i>=0] for f in F]); o.modifiers.new('c','COLLISION'); o.collision.thickness_outer=.004; o.collision.cloth_friction=8; return o
