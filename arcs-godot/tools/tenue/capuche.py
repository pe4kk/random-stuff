import os; exec(open(os.path.dirname(os.path.abspath(__file__))+'/base.py').read())
z=np.load(T+'veste_%s.npz'%sys.argv[1]); b=names.index('spine_03'); M=STEPS[8][b]; W1=np.zeros((1,len(names))); W1[0,b]=1
rig3=lambda P:lbs(P,np.repeat(W1,len(P),0),8)
# grande capuche (elle passe par-dessus le casque) : ouverte devant, cousue au col ; elle démarre déjà basculée dans le dos
nu,nv=44,30; V=[]; pin=[]
for j in range(nv+1):
    w=j/nv
    for i in range(nu+1):
        u=(i/nu-.5)*2; A=u*2.35; r0=np.array([.105*math.sin(A),.01+.098*math.cos(A)])           # couture du col : de la joue gauche à la joue droite par la nuque
        L=.30*(1-.22*u*u)                                                                        # longueur de tissu, plus grande dans l'axe du dos
        th=w*2.7; R=L/2.7*1.15; out=R*(1-math.cos(th)) ; dn=R*math.sin(th)                      # rouleau : monte, bascule vers l'arrière, redescend
        nrm=np.array([math.sin(A)*.55,max(.35,math.cos(A)*.6+.55)]); nrm/=np.linalg.norm(nrm)
        k=1-.45*w*abs(u)**1.5
        V.append((r0[0]*(1+.25*w)*k+nrm[0]*out*.55,r0[1]+nrm[1]*out*1.25+.012,1.585+.025*math.cos(A)*0+dn*.75-.10*w*w*(.4+.6*math.cos(A*.5)))); pin.append(1. if j==0 else .6 if j==1 else 0)
F=[(j*(nu+1)+i,j*(nu+1)+i+1,(j+1)*(nu+1)+i+1,(j+1)*(nu+1)+i) for j in range(nv) for i in range(nu)]
P0=np.array(V); v=mesh('Capuche',rig3(P0),F); static(lbs(dressed(),HW,8),[list(f) for f in faces],'corps8'); static(z['Q'],z['F'],'veste8')
Q=simulate(v,np.array(pin),60,mass=.15,bending_stiffness=6,tension_stiffness=30,compression_stiffness=25,shear_stiffness=10,shrink=-.02,air_damping=4); W=np.repeat(W1,len(P0),0); save(v,'capuche',P0,W,Q)
