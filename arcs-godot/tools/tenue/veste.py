import os; exec(open(os.path.dirname(os.path.abspath(__file__))+'/base.py').read())
HEM=.815; N=11000
# 1. forme de départ : haut du corps gonflé + buste droit + manches larges, fondus ensemble
up=mesh('haut',HP,faces); bisect(up,(0,0,1.02),(0,0,-1),lambda c:abs(c.x)<.35); bisect(up,(0,0,1.66),(0,0.1,1))
for s,g in (('l',1),('r',-1)):
    w=B['hand_'+s][0]; f=w-B['lowerarm_'+s][0]; f/=np.linalg.norm(f); bisect(up,w-f*.002,f,lambda c:c.x*g>.4)
islands(up); P=coords(up); P=lap(up,P,16); setc(up,P); P=P+norms(up)*.032; setc(up,lap(up,P,4)); bm=bmesh.new(); bm.from_mesh(up.data); bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary]); bm.to_mesh(up.data); bm.free()
zs=np.linspace(HEM-.03,1.40,26); n=48; a=np.arange(n)*2*math.pi/n; Rb=np.zeros((len(zs),n)); core=HP[(np.abs(HP[:,0])<.235)&(HP[:,2]>.7)&(HP[:,2]<1.5)]; cy=.0
for j,z in enumerate(zs):
    q=core[np.abs(core[:,2]-z)<.03]; q=q[np.abs(q[:,0])<(.215 if z>1.25 else .3)]
    for i in range(n): Rb[j,i]=((q[:,0]*math.cos(a[i])+(q[:,1]-cy)*math.sin(a[i])).max())      # enveloppe convexe : tissu tendu d'une hanche à l'autre
# rayon de l'enveloppe à partir de la fonction d'appui
Rr=np.zeros_like(Rb)
for i in range(n): Rr[:,i]=np.min([Rb[:,k]/max(math.cos(a[k]-a[i]),1e-3) if math.cos(a[k]-a[i])>.2 else np.full(len(zs),9.) for k in range(n)],0)
for _ in range(6): Rr=.5*Rr+.25*(np.roll(Rr,1,1)+np.roll(Rr,-1,1)); X=np.pad(Rr,((1,1),(0,0)),'edge'); Rr=.5*Rr+.25*(X[:-2]+X[2:])
Rr=Rr+.034+.014*smooth(1.25,.9,zs)[:,None]
bu=tubes('buste',np.stack([0*zs,0*zs+cy,zs],1),np.tile(np.array([[1,0,0],[0,1,0]],float),(len(zs),1,1)),Rr,n); parts=[up,bu]
for s in 'lr':
    a0,b0,c0=B['upperarm_'+s][0],B['lowerarm_'+s][0],B['hand_'+s][0]; t=np.linspace(0,1,14); C=np.r_[a0+(b0-a0)*(t[2:,None]),b0+(c0-b0)*t[1:,None]*.985]; d=np.gradient(C,axis=0); d/=np.linalg.norm(d,axis=1)[:,None]; u=np.cross(d,[0,1,0]); u/=np.linalg.norm(u,axis=1)[:,None]; v=np.cross(d,u)
    r=np.interp(np.linspace(0,1,len(C)),[0,.3,.5,.75,.93,1],[.094,.086,.083,.074,.063,.053]); parts.append(tubes('m'+s,C,np.stack([u,v],1),np.repeat(r[:,None],40,1),40))
only(parts[0]); [p.select_set(True) for p in parts]; bpy.ops.object.join(); v=parts[0]; v.name='Veste'
v.data.remesh_voxel_size=.009; only(v); bpy.ops.object.voxel_remesh(); setc(v,lap(v,coords(v),14)); quad(v,N)
# 2. ouvertures : ourlet, col, poignets
bisect(v,(0,.0,HEM),(0,-.10,-1),lambda c:abs(c.x)<.42 and c.z<1.05); bisect(v,(0,-.02,1.628),(0,.16,1))
for s,g in (('l',1),('r',-1)):
    w=B['hand_'+s][0]; f=w-B['lowerarm_'+s][0]; f/=np.linalg.norm(f); bisect(v,w-f*.014,f,lambda c:c.x*g>.4)
islands(v); clean(v); DP=dressed(); setc(v,outside(v,coords(v),DP,.012)); P0=coords(v); print('VESTE',len(P0),flush=True)
W=weights(P0,v,10,no=('head','thumb','index','middle','ring','pinky'))
z=np.load(T+'pantalon_b.npz'); R=unlbs(z['Q'],z['W'],8); pc=mesh('pant',R,[[i for i in f if i>=0] for f in z['F']]); bv=BVHTree.FromObject(pc,bpy.context.evaluated_depsgraph_get())
for k in range(4):
    for i,p in enumerate(P0):
        if p[2]<1.12:
            co,nn,_,d=bv.find_nearest(Vector(p)); s=(Vector(p)-co).dot(nn)
            if s<.010 and co.z<1.05: P0[i]=p+np.array(nn)*(.011-s)
    P0=lap(v,P0,2,.4)
setc(pc,lbs(R,z['W'],0)); keyed(pc,R,z['W']); pc.modifiers.new('c','COLLISION'); pc.collision.thickness_outer=.004
c=collider(DP,HW,faces); setc(v,lbs(P0,W,0)); keyed(v,P0,W)
dw=np.min([np.linalg.norm(P0-B['hand_'+s][0],axis=1) for s in 'lr'],0); pin=np.maximum(smooth(1.555,1.60,P0[:,2])*(np.abs(P0[:,0])<.2),smooth(.075,.055,dw)*.9)
K=dict(c=dict(mass=.2,bending_stiffness=5,tension_stiffness=30,compression_stiffness=20,shear_stiffness=8,shrink=-.06),a=dict(mass=.2,bending_stiffness=4,tension_stiffness=30,compression_stiffness=25,shear_stiffness=10,shrink=-.03),b=dict(mass=.2,bending_stiffness=12,tension_stiffness=30,compression_stiffness=20,shear_stiffness=8,shrink=-.045))[sys.argv[1]]
Q=simulate(v,pin,70,air_damping=4,**K); save(v,'veste_'+sys.argv[1],P0,W,Q)
