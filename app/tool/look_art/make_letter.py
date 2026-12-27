# The wax of the Love letter look: seal, drop and heart, with room for their shadow.
from letter import *
import math
def wax(name,N,sd,R,colour,extra,seed,rim=.70,depth=1.):
    x,y=np.mgrid[0:N,0:N][::-1].astype(np.float32); c=N/2
    t=np.clip(-sd/(R*.20),0,1); h=np.sqrt(1-(1-t)**2)*R*.20
    h=extra(x,y,h)
    h+=noise(N,N,N*.02,seed+4)*R*.006+noise(N,N,N*.07,seed+7)*R*.012
    h=blur(h.astype(np.float32),N*.007); gy,gx=np.gradient(h); nz=1/np.sqrt(1+(gx**2+gy**2)*2.2); nx,ny=-gx*1.5*nz,-gy*1.5*nz
    L=np.array([-.5,-.65,.57]); hv=L+np.array([0,0,1]); hv/=np.linalg.norm(hv); dif=np.clip(nx*L[0]+ny*L[1]+nz*L[2],0,1); sp=np.clip(nx*hv[0]+ny*hv[1]+nz*hv[2],0,1)
    col=hexc(colour)*(.30+1.02*dif[...,None])+(sp**38*.55+sp**9*.10)[...,None]*np.array([1,.86,.84])
    m=np.clip(.5-sd,0,1); P=N//4; mp=np.pad(m,P); sh=blur(np.roll(mp,int(N*.025),0),N*.02)[P:-P,P:-P]*.5
    edge=np.minimum(np.minimum(x,N-1-x),np.minimum(y,N-1-y)); sh=sh*ss(0,N*.03,edge)
    a=m+sh*(1-m); rgb=col*m[...,None]/np.maximum(a,1e-4)[...,None]; save(name,np.dstack([rgb,a]).astype(np.float32),92)
def round_(name,N,heart,seed):
    x,y=np.mgrid[0:N,0:N][::-1].astype(np.float32); c=N/2; R=N*.40; th=np.arctan2(y-c,x-c); d=np.hypot(x-c,y-c)
    rg=np.random.default_rng(seed); rad=R*np.ones_like(d)
    for k in range(2,9): rad+=R*.032*rg.normal()*np.cos(k*th+rg.uniform(0,6.3))
    def ex(x,y,h):
        h=h-ss(3,-3,(d-R*.70)*180/N)*R*.13*(1 if heart else .55)
        if heart:
            hx,hy=(x-c)/(R*.40),(c-y)/(R*.40)+.02; f=(hx**2+(hy*1.05+.12-np.abs(hx)**.75*.62)**2)
            h=h+ss(.16,-.16,np.sqrt(f)-.86)*R*.13
        return h
    wax(name,N,d-rad,R,'#b3122f',ex,seed)
def bez(p0,p1,p2,p3,n=14): return [tuple((1-t)**3*a+3*(1-t)**2*t*b+3*(1-t)*t*t*q+t**3*e for a,b,q,e in zip(p0,p1,p2,p3)) for t in np.linspace(0,1,n,endpoint=False)]
def heart(name,N,seed=4):
    x,y=np.mgrid[0:N,0:N][::-1].astype(np.float32); c=N/2; R=N*.40
    q=[((.5,1),(.2,.78),(0,.56),(0,.3)),((0,.3),(0,.1),(.14,0),(.27,0)),((.27,0),(.38,0),(.46,.07),(.5,.17)),((.5,.17),(.54,.07),(.62,0),(.73,0)),((.73,0),(.86,0),(1,.1),(1,.3)),((1,.3),(1,.56),(.8,.78),(.5,1))]
    pts=[((.09+.82*a)*N,(.10+.79*b)*N) for s in q for a,b in bez(*s)]
    sd=poly_sd(x,y,pts); sd=blur(sd,N*.012); th=np.arctan2(y-c,x-c); rg=np.random.default_rng(seed)
    for k in range(3,9): sd=sd-N*.0035*rg.normal()*np.cos(k*th+rg.uniform(0,6.3))
    def ex(x,y,h): return h-ss(3,-3,(sd+R*.34)*180/N)*R*.10
    wax(name,N,sd,R,'#b3122f',ex,seed)
round_('seal',400,True,3); round_('drop',108,False,8); heart('heart',280)
