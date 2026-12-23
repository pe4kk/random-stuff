import os; exec(open(os.path.dirname(os.path.abspath(__file__))+'/base.py').read())
n=48; a=np.arange(n)*2*math.pi/n; zs=np.linspace(.84,1.075,12); core=HP[(np.abs(HP[:,0])<.26)&(HP[:,2]>.78)&(HP[:,2]<1.12)]; Rr=np.zeros((len(zs),n))
for j,z in enumerate(zs):
    q=core[np.abs(core[:,2]-z)<.03]; h=np.array([(q[:,0]*math.cos(t)+q[:,1]*math.sin(t)).max() for t in a]); Rr[j]=[min(h[k]/math.cos(a[k]-a[i]) for k in range(n) if math.cos(a[k]-a[i])>.2) for i in range(n)]
for _ in range(4): Rr=.5*Rr+.25*(np.roll(Rr,1,1)+np.roll(Rr,-1,1)); X=np.pad(Rr,((1,1),(0,0)),'edge'); Rr=.5*Rr+.25*(X[:-2]+X[2:])
parts=[tubes('hanches',np.stack([0*zs,0*zs,zs],1),np.tile(np.array([[1,0,0],[0,1,0]],float),(len(zs),1,1)),Rr+.018,n)]
for s in 'lr':
    p0,p1=B['thigh_'+s][0]+[0,.012,-.02],B['calf_'+s][0]; p2=B['foot_'+s][0]; C=np.r_[p0+(p1-p0)*np.linspace(0,1,12)[:,None],p1+(p2-p1)*np.linspace(0,1,12)[1:,None]]; C[:,2]=np.linspace(C[0,2],.085,len(C))
    r=np.interp(np.linspace(0,1,len(C)),[0,.25,.5,.75,.9,1],[.108,.104,.092,.094,.102,.106]); R=np.repeat(r[:,None],40,1); parts.append(tubes('j'+s,C,np.tile(np.array([[1,0,0],[0,1,0]],float),(len(C),1,1)),R,40))
only(parts[0]); [p.select_set(True) for p in parts]; bpy.ops.object.join(); v=parts[0]; v.name='Pantalon'
v.data.remesh_voxel_size=.009; only(v); bpy.ops.object.voxel_remesh(); setc(v,lap(v,coords(v),14)); quad(v,8000)
bisect(v,(0,0,1.055),(0,0,1)); bisect(v,(0,0,.105),(0,0,-1)); islands(v); clean(v); DP=dressed(); setc(v,outside(v,coords(v),DP,.012)); P0=coords(v); print('PANTALON',len(P0),flush=True)
# une jambe ne suit jamais l'autre
W=weights(P0,v,10,no=('spine_02','spine_03','ball','foot')); L=[i for i,q in enumerate(names) if q.endswith('_l')]; Rg=[i for i,q in enumerate(names) if q.endswith('_r')]; k=smooth(-.02,.02,P0[:,0]); W[:,L]*=k[:,None]; W[:,Rg]*=(1-k)[:,None]; W/=W.sum(1,keepdims=True)
c=collider(DP,HW,faces); setc(v,lbs(P0,W,0)); keyed(v,P0,W); pin=smooth(1.0,1.04,P0[:,2])
K=dict(a=dict(mass=.2,bending_stiffness=4,tension_stiffness=30,compression_stiffness=25,shear_stiffness=10,shrink=-.03),b=dict(mass=.2,bending_stiffness=12,tension_stiffness=30,compression_stiffness=20,shear_stiffness=8,shrink=-.045))[sys.argv[1]]
Q=simulate(v,pin,70,air_damping=4,**K); save(v,'pantalon_'+sys.argv[1],P0,W,Q)
