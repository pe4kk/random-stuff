import os; exec(open(os.path.dirname(os.path.abspath(__file__))+'/base.py').read())
# petit sac freeride (22 L) : toile gonflée et plissée par simulation, bretelles tendues sur la veste. Repère « torse » : droit, dos vers +Y.  -> sac.npz
from scipy.spatial import ConvexHull
z=np.load(T+'veste_c.npz'); b=names.index('spine_03'); M=STEPS[8][b]; R3,t3=M[:,:3],M[:,3]
up=lambda Q:b2((g2(Q)-t3)@np.linalg.inv(R3).T); down=lambda P:b2(g2(P)@R3.T+t3)
J=up(z['Q']); arm=z['W'][:,[i for i,n in enumerate(names) if any(k in n for k in('upperarm','lowerarm','hand'))]].sum(1)
TR=np.array([t for f in z['F'] for t in ((f[0],f[1],f[2]),(f[0],f[2],f[3])) if min(t)>=0]); TR=TR[(arm[TR]<.5).all(1)]
def loop(p0,n):
    """tour de sangle bien tendu : enveloppe convexe de la veste dans le plan (p0,n)"""
    n=n/np.linalg.norm(n); d=(J-p0)@n; pts=[]
    for i,j in ((0,1),(1,2),(2,0)):
        a,c=TR[:,i],TR[:,j]; k=d[a]*d[c]<0; a,c=a[k],c[k]; w=(d[a]/(d[a]-d[c]))[:,None]; pts.append(J[a]*(1-w)+J[c]*w)
    pts=np.concatenate(pts); e1=np.cross(n,[0,0,1.]); e1=e1/np.linalg.norm(e1) if np.linalg.norm(e1)>.3 else np.array([1.,0,0]); e1-=n*(e1@n); e1/=np.linalg.norm(e1); e2=np.cross(n,e1); q=np.stack([(pts-p0)@e1,(pts-p0)@e2],1); h=q[ConvexHull(q).vertices]; h=np.r_[h,h[:1]]
    s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(h,axis=0),axis=1))]; u=np.linspace(0,s[-1],400,endpoint=False); h=np.stack([np.interp(u,s,h[:,k]) for k in (0,1)],1)
    for _ in range(6): h=.5*h+.25*(np.roll(h,1,0)+np.roll(h,-1,0))
    c=h.mean(0); t=np.roll(h,-1,0)-np.roll(h,1,0); o=np.stack([t[:,1],-t[:,0]],1); o/=np.linalg.norm(o,axis=1)[:,None]; o*=np.sign(((h-c)*o).sum(1).mean()); return p0+h[:,:1]*e1+h[:,1:]*e2, o[:,:1]*e1+o[:,1:]*e2, n
def arc(L,a,c,via,m=48):
    P,O,n=L; i,k,v=[int(np.argmin(np.linalg.norm(P-np.array(q),axis=1))) for q in (a,c,via)]; N=len(P); f=(k-i)%N; ix=(i+np.linspace(0,f,m)) if (v-i)%N<=f else (i-np.linspace(0,N-f,m)); g=lambda A:np.stack([np.interp(ix%N,np.arange(N+1),np.r_[A[:,q],A[0,q]]) for q in range(3)],1); o=g(O); return g(P),o/np.linalg.norm(o,axis=1)[:,None],n
ITEMS=[]      # (sommets, faces, matière, souplesse) ; matière : 0 toile, 1 sangle, 2 plastique, 3 mousse des bretelles
def band(A,wid,th,mat,lift=.003,n=10,taper=None):
    P,O,nn=A; m=len(P); V=[]
    for i in range(m):
        w=wid*(taper(i/(m-1)) if taper else 1)/2
        for k in range(n):
            a=2*math.pi*k/n; c,s=math.cos(a),math.sin(a); V.append(P[i]+nn*w*math.copysign(abs(c)**.5,c)+O[i]*(lift+th/2+th/2*math.copysign(abs(s)**.6,s)))
    F=[(i*n+k,i*n+(k+1)%n,(i+1)*n+(k+1)%n,(i+1)*n+k) for i in range(m-1) for k in range(n)]+[tuple(range(n))[::-1],tuple((m-1)*n+k for k in range(n))]; ITEMS.append((np.array(V),F,mat,1.))
def brick(c,sz,mat,X=(1,0,0),Y=(0,1,0),soft=0.):
    X,Y=np.array(X,float),np.array(Y,float); X/=np.linalg.norm(X); Y-=X*(X@Y); Y/=np.linalg.norm(Y); Zz=np.cross(X,Y); bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts: v.co=[v.co[i]*sz[i] for i in range(3)]
    bmesh.ops.bevel(bm,geom=bm.edges[:],offset=min(sz)*.28,segments=2,affect='EDGES'); bm.verts.index_update(); ITEMS.append((np.array([v.co for v in bm.verts])@np.stack([X,Y,Zz])+np.array(c),[tuple(v.index for v in f.verts) for f in bm.faces],mat,soft)); bm.free()
# --- dos de la veste le long de la colonne
core=(np.abs(J[:,0])<.09)&(arm<.3)
def back(h): k=core&(np.abs(J[:,2]-h)<.02); return J[k,1].max() if k.any() else np.nan
ZS=np.linspace(.96,1.50,28); BK=np.array([back(h) for h in ZS]); print('dos',dict(zip(ZS.round(2)[::3],BK.round(3)[::3])),'col',J[arm<.3][:,2].max().round(3)); ok=~np.isnan(BK); pf=np.polyfit(ZS[ok],BK[ok],2); bk=lambda h:np.maximum(np.polyval(pf,h),np.interp(h,ZS[ok],BK[ok]))-.004
def sack(z0,z1,hw,dp,y0,nu,nv,ex=3.0,pinch=()):
    """volume cousu : section en rectangle arrondi, fond et dessus arrondis"""
    V=[]; pin=[]
    for j in range(nv+1):
        w=j/nv; s=w*2-1; cap=(1-abs(s)**5)**(1/3.2) if abs(s)<1 else 0; h=z0+(z1-z0)*w; cap=max(cap,.12); 
        for i in range(nu):
            a=2*math.pi*i/nu; c,q=math.cos(a),math.sin(a); r=(abs(c)**ex+abs(q)**ex)**(-1/ex); x=r*c*hw(w)*(.55+.45*cap); y=(r*q*.5+.5); d=dp(w)*cap; V.append((x,y0(h)+(y*d if q>-.2 else y*d),h)); seam=abs(abs(a/math.pi*2%2-1)-.0)<0
            pin.append(max([0]+[k for zz,k in pinch if abs(h-zz)<(z1-z0)/nv*.75]+([1.] if q<-.35 else [])+([.9] if j in(0,nv) else [])))
    F=[(j*nu+i,j*nu+(i+1)%nu,(j+1)*nu+(i+1)%nu,(j+1)*nu+i) for j in range(nv) for i in range(nu)]+[tuple(range(nu))[::-1],tuple(nv*nu+i for i in range(nu))]
    return np.array(V),F,np.array(pin)
def puff(nm,V,F,pin,press,frames=26,**k):
    o=mesh(nm,V,F); g=o.vertex_groups.new(name='pin'); [g.add([int(i)],float(pin[i]),'REPLACE') for i in np.where(pin>.01)[0]]
    m=o.modifiers.new('Cloth','CLOTH'); s=m.settings; s.vertex_group_mass='pin'; s.use_pressure=True; s.uniform_pressure_force=press; s.quality=6; s.mass=.25; s.tension_stiffness=40; s.compression_stiffness=40; s.shear_stiffness=15; s.bending_stiffness=k.get('bend',1.5); s.air_damping=5; s.shrink_min=k.get('shrink',-.05); s.effector_weights.gravity=.5; m.collision_settings.use_collision=False; m.point_cache.frame_end=frames; sc=bpy.context.scene; sc.frame_start=1; sc.frame_end=frames
    for f in range(1,frames+1): sc.frame_set(f)
    e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); Q=coords(e); bpy.data.objects.remove(o); print('SAC',nm,len(Q),np.abs(Q-V).max().round(3),flush=True); return Q
Z0,Z1=1.005,1.455; hw=lambda w:.142-.020*w**2-.006*(1-w)**4; dp=lambda w:.150-.062*w**1.6
P1=.33; P2=.70; V,F,pin=sack(Z0,Z1,hw,dp,bk,72,52,3.0,[(Z0+(Z1-Z0)*P1,.55),(Z0+(Z1-Z0)*P2,.55)]); Q=puff('corps',V,F,pin,2.6); ITEMS.append((Q,F,0,0.))
out=lambda h,x=0.:Q[np.argmin(np.abs(Q[:,2]-h)*2+np.abs(Q[:,0]-x)-Q[:,1]*3)][1]
# poche avant (pelle, sonde), couture à soufflet
V2,F2,p2=sack(1.030,1.285,lambda w:.104-.012*w,lambda w:.052-.012*w,lambda h:np.array([out(v)-.020 for v in np.atleast_1d(h)])[0],60,30,3.4); Q2=puff('poche',V2,F2,np.maximum(p2,0),2.2); ITEMS.append((Q2,F2,0,0.)); out2=lambda h,x=0.:Q2[np.argmin(np.abs(Q2[:,2]-h)*2+np.abs(Q2[:,0]-x)-Q2[:,1]*3)][1]
# fermetures : boudin étanche + curseur
def cord(P,r,mat,n=6):
    P=np.array(P); t=np.gradient(P,axis=0); t/=np.linalg.norm(t,axis=1)[:,None]; A=np.cross(t,[0,1.,.01]); A/=np.linalg.norm(A,axis=1)[:,None]; Bn=np.cross(t,A); m=len(P)
    ITEMS.append((np.array([P[i]+r*(A[i]*math.cos(2*math.pi*k/n)+Bn[i]*math.sin(2*math.pi*k/n)) for i in range(m) for k in range(n)]),[(i*n+k,i*n+(k+1)%n,(i+1)*n+(k+1)%n,(i+1)*n+k) for i in range(m-1) for k in range(n)]+[tuple(range(n))[::-1],tuple((m-1)*n+k for k in range(n))],mat,0.))
def on(Qs,P,e=.001):
    kd=BVHTree.FromPolygons([Vector(q) for q in Qs[0]],Qs[1]); R=[]
    for p in P: h=kd.ray_cast(Vector((p[0],p[1]+.5,p[2])),Vector((0,-1,0))); R.append(np.array(h[0])+[0,e,0] if h[0] else np.array(p))
    R=np.array(R); 
    for _ in range(3): R[1:-1]=.5*R[1:-1]+.25*(R[2:]+R[:-2])
    return R
a=np.linspace(math.pi*1.02,-math.pi*.02,46); cord(on((Q2,F2),[(.082*math.cos(t),.2,1.170+.092*math.sin(t)) for t in a]),.0032,1)
a=np.linspace(math.pi*1.10,-math.pi*.10,60); cord(on((Q,F),[(.112*math.cos(t),.2,1.335+.088*math.sin(t)) for t in a]),.0036,1)
for x,h,qq in((.040,1.258,(Q2,F2)),(-.050,1.414,(Q,F))): p=on(qq,[(x,.2,h)]*3)[1]; brick(p+[0,.004,-.012],(.007,.004,.030),2)
# sangles de compression autour du volume, boucles, poignée, sangle porte-skis en diagonale
def ringb(h,wid,x1=1.02):
    k=np.abs(Q[:,2]-h)<.012; q=Q[k][:,:2]; hl=q[ConvexHull(q).vertices]; c=np.array([0,q[:,1].min()+.02]); L=[]; O=[]
    for t in np.linspace(-.05*math.pi,1.05*math.pi,50):
        d=np.array([math.cos(t),math.sin(t)]); pr=max(np.dot(v-c,d) for v in hl); L.append((c+d*0,d,pr))
    hp=np.r_[hl,hl[:1]]; P=[]
    for c0,d,_ in L:
        best=0
        for i in range(len(hp)-1):
            e=hp[i+1]-hp[i]; dn=d[0]*e[1]-d[1]*e[0]
            if abs(dn)>1e-9:
                g=hp[i]-c0; s=(g[0]*e[1]-g[1]*e[0])/dn; u=(g[0]*d[1]-g[1]*d[0])/dn
                if s>0 and -.001<=u<=1.001: best=max(best,s)
        P.append((*(c0+d*best),h)); 
    P=np.array(P); t=np.gradient(P,axis=0); o=np.stack([t[:,1],-t[:,0],0*t[:,0]],1); o/=np.linalg.norm(o,axis=1)[:,None]; o*=np.sign((o[:,1]).sum()); band((P,o,np.array([0,0,1.])),wid,.0022,1,.0005); return P,o
for h in (Z0+(Z1-Z0)*P1+.0,Z0+(Z1-Z0)*P2):
    P,o=ringb(h,.019)
    for s in (9,40): brick(P[s]+o[s]*.005,(.034,.010,.026),2,np.gradient(P,axis=0)[s],o[s])
hz=np.linspace(0,1,16); top=Q[np.argmax(Q[:,2])]; cord([(-.032+.064*t,bk(1.45)+.030,Z1-.010+.040*math.sin(math.pi*t)) for t in hz],.0052,1)
# --- bretelles : mousse galbée de l'omoplate à la poitrine, sangle sous le bras jusqu'au bas du sac, lombaire, poitrine
yf=lambda h:J[(arm<.3)&(np.abs(J[:,2]-h)<.03)][:,1].min()
for s in (1,-1):
    A=np.array([s*.070,bk(1.40)+.01,1.405]); Bp=np.array([s*.108,yf(1.27),1.255]); C=np.array([s*.103,0,1.56]); n=np.cross(Bp-A,C-A); L=loop(A,n); ar=arc(L,A,Bp,C,60); band(ar,.060,.013,3,.004,14,lambda t:.80+.25*math.sin(math.pi*min(1,t*1.15))-.30*max(0,t-.8)/.2); band(arc(L,A,Bp,C,60),.022,.003,1,.0165)
    print('bretelle',ar[0][[0,20,40,59]].round(3).tolist())
    D=np.array([s*.135,bk(1.07)+.012,1.065]); m=np.array([s*.17,.02,1.13]); n=np.cross(D-Bp,m-Bp); L=loop(Bp,n); ar2=arc(L,Bp,D,m,40); band(ar2,.020,.0022,1,.003); brick(ar[0][-1]+ar[1][-1]*.012,(.030,.012,.034),2,np.cross(ar[1][-1],[0,0,1]),ar[1][-1],1.)
h=1.075; L=loop(np.array([0,0,h-.02]),np.array([0,-.10,1.])); a0=[.128,bk(h)+.01,h]; a1=[-.128,bk(h)+.01,h]; f=[0,yf(h),h]; ar=arc(L,a0,a1,f,90); band(ar,.032,.003,1,.003); k=45; brick(ar[0][k]+ar[1][k]*.010,(.052,.012,.036),2,(1,0,0),ar[1][k],1.)
for s in (0,1): sub=slice(2,22) if s==0 else slice(68,88); band((ar[0][sub],ar[1][sub],ar[2]),.062,.012,3,.002,14,lambda t:.75+.25*math.sin(math.pi*t))
h=1.335; L=loop(np.array([0,0,h]),np.array([0,0,1.])); y=yf(h); ar=arc(L,[.112,y,h],[-.112,y,h],[0,y,h],30); band(ar,.019,.0025,1,.010); brick(ar[0][15]+ar[1][15]*.016,(.036,.010,.026),2,(1,0,0),ar[1][15],1.)
# --- poids : sac rigide (haut et bas du dos), sangles collées à la veste
kd=KDTree(len(J)); [kd.insert(p,i) for i,p in enumerate(J)]; kd.balance(); i3,i2,i1=[names.index('spine_0%d'%k) for k in (3,2,1)]; PP=[];FF=[];MM=[];WW=[]; k=0
for V,F,mat,soft in ITEMS:
    V=np.array(V); W=np.zeros((len(V),len(names))); g=smooth(1.10,1.40,V[:,2]); l=.7*smooth(1.20,1.00,V[:,2]); W[:,i3]=g*(1-l); W[:,i1]=l; W[:,i2]=1-g*(1-l)-l
    if soft>0:
        for v,p in enumerate(V):
            w=0
            for co,i,d in kd.find_n(p,8): W[v]=W[v]*(1 if w else 0)+z['W'][i]/(d+.01); w=1
            W[v]/=W[v].sum()
    PP.append(V); FF+=[[i+k for i in f] for f in F]; MM+=[mat]*len(F); WW.append(W); k+=len(V)
PP=np.concatenate(PP); WW=np.concatenate(WW); mx=max(map(len,FF)); np.savez(T+'sac.npz',P=PP,Q=down(PP),W=WW,F=np.array([f+[-1]*(mx-len(f)) for f in FF]),M=np.array(MM)); print('SAC total',len(PP),'sommets',len(FF),'faces')
if len(sys.argv)>1:
    P=np.load(T+'pantalon_b.npz'); show([(z['Q'],z['F'],1),(P['Q'],P['F'],0),(down(PP),[f+[-1] for f in FF],0)],sys.argv[1],[((1.7,2.6,2.0),(0,.05,1.05)),((-1.2,-2.6,1.7),(0,-.1,1.05)),((2.9,.1,1.4),(0,0,1.05)),((0.1,2.9,1.9),(0,.05,1.05))],600)
