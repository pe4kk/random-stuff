"""dessin des vêtements : hauteur (m) -> relief, teinte, brillance ; en mètres dans le patron"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
N=2048; sm=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def seg(X,Y,p,q):
    d=np.array(q,float)-p; L=np.hypot(*d); d/=L; t=np.clip((X-p[0])*d[0]+(Y-p[1])*d[1],0,L); return np.hypot(X-p[0]-t*d[0],Y-p[1]-t*d[1]),t,L
def poly(X,Y,pts): R=[seg(X,Y,a,b) for a,b in zip(pts,pts[1:])]; D=np.stack([r[0] for r in R]); k=D.argmin(0); s=np.cumsum([0]+[r[2] for r in R]); return np.take_along_axis(D,k[None],0)[0],np.take_along_axis(np.stack([r[1]+s[i] for i,r in enumerate(R)]),k[None],0)[0]
def box(X,Y,c,h,r=.008,a=0.): x=(X-c[0])*np.cos(a)+(Y-c[1])*np.sin(a); y=-(X-c[0])*np.sin(a)+(Y-c[1])*np.cos(a); qx=np.abs(x)-h[0]+r; qy=np.abs(y)-h[1]+r; return np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-r
class Toile:
    def __init__(s,X,Y): s.X,s.Y=X,Y; s.h=np.zeros_like(X); s.t=np.ones_like(X); s.r=np.full_like(X,.62); s.m=np.zeros_like(X)      # hauteur, teinte, rugosité, contraste (panneau)
    def piqure(s,d,l,w=.0009): s.h-=.0009*np.exp(-(d/w)**2)*(np.mod(l,.0042)<.0029); s.t*=1+.45*np.exp(-(d/w)**2)*(np.mod(l,.0042)<.0029); s.h-=.0003*np.exp(-(d/.0022)**2)
    def couture(s,pts,dbl=.005):
        d,l=poly(s.X,s.Y,pts); s.h-=.0022*np.exp(-(d/.0016)**2); s.h+=.0010*np.exp(-((d-.004)/.004)**2); s.piqure(d-dbl,l); s.t*=1-.35*np.exp(-(d/.0014)**2)
    def zip(s,pts,w=.0075,teeth=False):
        d,l=poly(s.X,s.Y,pts); L=l.max(); b=1-sm(w-.0008,w+.0008,d); s.h+=.0010*(1-sm(w,w+.004,d))-.0014*b*(d>.0011); s.r=s.r*(1-b)+.30*b; s.t=s.t*(1+.55*b); s.h-=.0018*np.exp(-(d/.0008)**2)
        if teeth: k=(d<.0035); s.h+=k*.0011*(np.mod(l,.0032)<.0018); s.r=np.where(k,.25,s.r)
        s.piqure(d-w-.003,l); 
        for e,sg in ((pts[0],1),(pts[-1],-1)): q=np.hypot(s.X-e[0],s.Y-e[1])-.0085; s.h+=.0012*(1-sm(-.001,.001,q))
        # tirette
        a,b_=np.array(pts[0],float),np.array(pts[1],float); u=(b_-a)/np.linalg.norm(b_-a); p=a+u*.012; d2,_,_=seg(s.X,s.Y,p,p+u*.030); k=1-sm(.0030,.0040,d2); s.h+=.0026*k; s.r=s.r*(1-k)+.35*k; s.t=s.t*(1-k)+3.2*k
    def plaque(s,d,e=.0016,rough=None,tint=None,stitch=True,l=None):
        k=1-sm(-.0014,.0004,d); s.h+=e*k
        if rough is not None: s.r=s.r*(1-k)+rough*k
        if tint is not None: s.t=s.t*(1-k)+tint*k
        if stitch: s.piqure(d+.004,(s.X+s.Y) if l is None else l)
    def panneau(s,k): s.m=np.maximum(s.m,k)
    def logo(s,c,w,g=6.):
        x=(s.X-c[0])/w; y=(s.Y-c[1])/w; a=(y<.42-1.05*np.abs(x))&(y>-.30); b=(y<.18-1.05*np.abs(x-.33))&(y>-.30)&(y<.42-1.05*np.abs(x)-.14+9*(np.abs(x-.33)<.4)); cut=np.abs(y-(.02+.35*x))<.045; k=gaussian_filter(((a|b)&~cut).astype(float),.8); s.t=s.t*(1-k)+g*k; s.r=s.r*(1-k)+.38*k; s.h+=.0004*k
    def ecrit(s,nm,px,py):
        H=s.h; gx=np.gradient(H,axis=1)/px; gy=np.gradient(H,axis=0)/py; n=np.stack([-gx,-gy,np.ones_like(H)],2); n/=np.linalg.norm(n,axis=2,keepdims=True)
        im=lambda a:Image.fromarray(np.flipud(np.clip(a*255,0,255).astype(np.uint8)))
        im(n*.5+.5).save(nm+'_relief.png'); im(np.stack([np.clip(s.t/8,0,1)**.5,s.r,s.m],2)).save(nm+'_matiere.png')
# ------------------------------------------------ veste : moitié haute = buste (tour complet), moitié basse = manche
v,u=np.mgrid[0:N,0:N]/N+.5/N; TOUR,Z0,Z1=1.26,.78,1.74; LONG=.66; MT=.50
def veste(nm):
    h=N//2; X=(u[:h]-.5)*TOUR; Y=Z0+(v[:h]*2)*(Z1-Z0); T=Toile(X,Y); A=np.abs(X)
    T.panneau(sm(-.002,.002,Y-(1.405+.30*np.clip(A-.16,0,.16)-.05*np.cos(np.clip(A/.63,0,1)*np.pi))))      # empiècement d'épaules, tissu renforcé
    e=lambda x:1.405+.30*min(max(abs(x)-.16,0),.16)-.05*np.cos(min(abs(x)/.63,1)*np.pi); xs=np.linspace(-.63,.63,61); T.couture([(x,e(x)) for x in xs])
    for g in (-1,1):
        T.couture([(g*.27,1.40),(g*.285,1.25),(g*.275,1.05),(g*.29,.80)]); T.couture([(g*.40,1.42),(g*.44,1.2),(g*.42,1.0),(g*.40,.80)])
        T.panneau(sm(.002,-.002,np.abs(A-(.345+.015*np.sin(Y*7)))-.062)*sm(1.30,1.26,Y)*0)
        T.zip([(g*.060,1.345),(g*.118,1.215)]); T.zip([(g*.175,1.10),(g*.215,.935)],.009)
        d,l=poly(X,Y,[(g*.345,1.36),(g*.35,1.12)]); T.h+=.0008*(1-sm(.010,.012,d)); T.zip([(g*.345,1.36),(g*.35,1.12)],.006)
    # dos : couture en V, bas du dos plus long
    T.couture([(-.63,1.12),(-.50,1.09),(-.42,1.03)]); T.couture([(.63,1.12),(.50,1.09),(.42,1.03)])
    d=A-.017; T.plaque(d,.0022,stitch=True,l=Y); T.zip([(0,1.71),(0,.80)],.0055,True)
    d=np.abs(Y-.838); T.piqure(d,X); T.piqure(np.abs(Y-.832),X); T.h+=.0010*sm(.84,.836,Y)
    T.logo((.095,1.385),.034); T.logo((-.63+.0,1.365),.001)
    Xb=np.where(X>0,X-.63,X+.63); B=Toile(Xb,Y); B.h=T.h; B.t=T.t; B.r=T.r; B.m=T.m; B.logo((0,1.235),.075,3.2)
    # manche
    X2=(u[:h]-.5)*MT; Y2=(v[:h]*2)*LONG; M=Toile(X2,Y2)                       # Y2 : 0 à l'épaule
    M.couture([(-.245,0),(-.245,.66)]); M.couture([(.05,.0),(.06,.25),(.03,.40),(.05,.60)]); M.panneau(sm(-.002,.002,.085-Y2-.10*np.abs(X2)))
    M.couture([(x,.085-.10*abs(x)) for x in np.linspace(-.25,.25,31)])
    for y0 in (.27,.345): M.couture([(-.24,y0),(-.12,y0+(.02 if y0<.3 else -.02)),(-.02,y0)])
    M.zip([(.115,.40),(.115,.50)],.006); M.plaque(box(X2,Y2,(-.01,.590),(.062,.0165),.006),.0026,.75,.8); M.plaque(box(X2,Y2,(-.052,.590),(.014,.0135),.004),.0014,.45,1.3)
    M.piqure(np.abs(Y2-.612),X2); M.h+=.0008*sm(.606,.612,Y2); M.logo((.10,.17),.030,5.)
    O=Toile(u,v); 
    for k in 'htrm': setattr(O,k,np.r_[getattr(M,k),getattr(B,k)])
    # relief : échelles différentes en haut et en bas
    px=np.r_[np.full((h,N),MT/N),np.full((h,N),TOUR/N)]; py=np.r_[np.full((h,N),LONG/h),np.full((h,N),(Z1-Z0)/h)]; O.ecrit(nm,px,py)
P0Z,P1Z,PT=.08,1.08,.70
def pantalon(nm):
    X=(u-.5)*PT; Y=P0Z+v*(P1Z-P0Z); T=Toile(X,Y)                               # X : 0 devant, + vers l'extérieur de la jambe
    T.couture([(.175,1.08),(.185,.60),(.175,.08)]); T.couture([(-.175,.92),(-.17,.5),(-.175,.08)]); 
    for y0,b in ((.655,.018),(.455,-.018)): T.couture([(x,y0+b*np.cos(x/.17*1.57)) for x in np.linspace(-.17,.17,21)]); 
    T.couture([(-.17,.60),(-.09,.56),(-.17,.52)]) if 0 else None
    T.panneau(np.maximum(sm(-.002,.002,.655+.018*np.cos(np.clip(X/.17,-1,1)*1.57)-Y)*sm(-.002,.002,Y-.455+.018*np.cos(np.clip(X/.17,-1,1)*1.57))*(np.abs(X)<.175),sm(.002,-.002,box(X,Y,(-.19,.19),(.075,.12),.02))))
    T.couture([(-.115,.30),(-.115,.08)]); T.couture([(-.265,.30),(-.265,.08)]); T.couture([(-.115,.31),(-.265,.31)])
    d=box(X,Y,(.195,.755),(.072,.088),.012); T.plaque(d,.0032); d=box(X,Y,(.195,.826),(.077,.024),.008); T.plaque(d,.0026); T.logo((.150,.70),.028,5.)
    T.zip([(.07,1.0),(.135,.875)],.007); T.zip([(-.30,.86),(-.30,.62)],.006); T.zip([(.30,.98),(.33,.90)],.007)
    T.piqure(np.abs(Y-.125),X); T.piqure(np.abs(Y-.119),X); T.zip([(.20,.115),(.20,.30)],.0065); T.ecrit(nm,PT/N,(P1Z-P0Z)/N)
if __name__=='__main__':
    import sys; veste(sys.argv[1]+'/tenue_veste'); pantalon(sys.argv[1]+'/tenue_pantalon')
