# dévers (pente en travers) des pistes et cassure au bord
import numpy as np,json,sys
from scipy.ndimage import map_coordinates as mc, gaussian_filter1d as gf
q_=[np.fromfile('%s/core_low_%d.f32'%(sys.argv[1],k),'<f4').reshape(2048,2048) for k in range(4)]; h=np.block([[q_[0],q_[1]],[q_[2],q_[3]]])      # argument : le dossier data; H=lambda x,z:mc(h,[(z+2048)/2-.5,(x+2048)/2-.5],order=1,mode='nearest')
P={}
for p in json.load(open('data/features.json'))['pistes']:
    if p.get('area') or len(p['pts'])<2: continue
    q=np.array(p['pts'],float); L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]
    if L[-1]<80: continue
    s=np.arange(0,L[-1],10.); c=np.stack([gf(np.interp(s,L,q[:,k]),2,mode='nearest') for k in(0,1)],1)
    c=c[(np.abs(c-2048)<3998).all(1)]
    if len(c)<4: continue
    t=np.gradient(c,axis=0); t/=np.linalg.norm(t,axis=1)[:,None]; n=np.stack([-t[:,1],t[:,0]],1)
    f=lambda a:H(*(c+n*a).T)
    r=5 if str(p['name'] or '').startswith(('Route','Accès','Ski tranquille','Courbaton','Tommelet','Chemin')) else 12      # chemins étroits : mesurés sur leur largeur
    dev=np.degrees(np.arctan((f(r)-f(-r))/(2*r))); al=np.degrees(np.arctan(np.abs(np.gradient(f(0),10))))
    out=[np.degrees(np.arctan((f(sg*45)-f(sg*28))/17))*sg for sg in(-1,1)]
    P.setdefault((p['name'],p['diff']),[]).append((np.abs(dev),al,np.abs(out[0]-dev),np.abs(out[1]-dev)))
print("piste | dévers médian, 90% | pente | écart de pente bord")
for k,v in sorted(P.items(),key=lambda k:(k[0][1],k[0][0] or '')):
    a=[np.concatenate([x[i] for x in v]) for i in range(4)]
    print("%-26s %-12s %4.1f° %4.1f° | %4.1f° | %4.1f° (n=%d)"%(k[0],k[1],np.median(a[0]),np.percentile(a[0],90),np.median(a[1]),np.median(np.r_[a[2],a[3]]),len(a[0])))
