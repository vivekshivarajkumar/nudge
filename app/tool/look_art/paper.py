from mat import *
import math,sys
_g={}
def grain(h,w,seed=0):
    k=(h,w,seed)
    if k not in _g:
        fib=blur(np.random.default_rng(seed+9).normal(size=(h,w)).astype(np.float32),1.1); fib/=fib.std()
        _g[k]=.55*noise(h,w,.7,seed)+.6*fib+.55*noise(h,w,7,seed+1)
    return _g[k]
class Sheet:
    """premultiplied RGBA canvas that papers are laid on, lowest first"""
    def __init__(s,w,h,color=None,seed=0,tex=.018):
        s.w,s.h=int(w*S),int(h*S); s.rgb=np.zeros((s.h,s.w,3),np.float32); s.a=np.zeros((s.h,s.w),np.float32); s.x,s.y=grid(s.h,s.w); s.x=s.x/S; s.y=s.y/S; s.n=seed
        if color: s.rgb[:]=hexc(color)*(1+tex*grain(s.h,s.w,seed))[...,None]; s.a[:]=1
    def lay(s,sd,color,lift=5,dark=.34,tex=.018,edge=.10,shade=None):
        s.n+=1; m=np.clip(.5-sd*S,0,1).astype(np.float32)
        for dx,dy,b,k in ((lift*.35,lift*.8,lift*.75,dark),(0.3,.8,.7,dark*.7)):
            sh=np.roll(np.roll(m,int(dy*S),0),int(dx*S),1); sh[:int(dy*S)]=sh[int(dy*S)]
            sh=blur(sh,b*S)*k; s.rgb*=(1-sh)[...,None]; s.a=s.a*(1-sh)+sh
        gy,gx=np.gradient(sd.astype(np.float32)); e=np.exp(-(np.clip(-sd,0,None)/.7)**2); lit=(-gx*.5-gy*.8)*S
        t=1+tex*grain(s.h,s.w,s.n%5)+edge*e*np.clip(lit,-1,1)
        if shade is not None: t=t*shade
        c=np.clip(hexc(color)*t[...,None],0,1); s.rgb=s.rgb*(1-m)[...,None]+c*m[...,None]; s.a=s.a*(1-m)+m; return s
    def save(s,name,opaque=False,q=86):
        if opaque: return save(name,s.rgb,q)
        a=np.clip(s.a,0,1); save(name,np.dstack([s.rgb/np.maximum(a,1e-4)[...,None],a]),q)
def cap(x,y,ax,ay,bx,by,r1,r2):
    ex,ey=bx-ax,by-ay; t=np.clip(((x-ax)*ex+(y-ay)*ey)/(ex*ex+ey*ey+1e-9),0,1); return np.hypot(x-ax-ex*t,y-ay-ey*t)-(r1+(r2-r1)*t)
def smin(a,b,k): h=np.clip(.5+.5*(b-a)/k,0,1); return b*(1-h)+a*h-k*h*(1-h)
def frond(x,y,ox,oy,L,ang,n=6,fat=1.,curl=.5,k=5):
    """the leafy shape one gets by cutting freehand with scissors"""
    d=None; px,py=ox,oy; a=ang; st=L/n
    for i in range(n+1):
        t=i/n; w=L*.17*fat*(1-.55*t); nx,ny=px+math.cos(a)*st,py+math.sin(a)*st
        c=cap(x,y,px,py,nx,ny,L*.055*fat*(1.1-.5*t),L*.05*fat*(1.1-.5*t)); d=c if d is None else smin(d,c,k)
        if i>0:
            for sd in (-1,1):
                q=a+sd*(1.0-.25*t); ln=L*.34*(1-.45*abs(t-.35)*1.4)*(1+.12*math.sin(i*2.3+sd)); d=smin(d,cap(x,y,px,py,px+math.cos(q)*ln,py+math.sin(q)*ln,L*.045*fat,L*.062*fat),k)
        px,py=nx,ny; a+=curl/n
    return d
def blob(x,y,cx,cy,r,seed,amp=.08,sq=1.):
    rg=np.random.default_rng(seed); th=np.arctan2(y-cy,(x-cx)/sq); rr_=r*np.ones_like(x)
    for k in range(2,6): rr_=rr_+r*amp*rg.normal()/k*1.6*np.cos(k*th+rg.uniform(0,6.3))
    return np.hypot((x-cx)/sq,y-cy)-rr_
def wavy(x,seed,amp,lam):
    rg=np.random.default_rng(seed); return sum(amp/(i+1)*np.sin(x/lam*(i+1)*1.7+rg.uniform(0,6.3)) for i in range(4))
def torn(x,seed,amp):
    n=noise(1,4096,5,seed)[0]*.55+noise(1,4096,22,seed+1)[0]*.8+np.random.default_rng(seed).normal(size=4096)*.10
    return np.interp(x*5,np.arange(4096),n).astype(np.float32)*amp
