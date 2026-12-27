import numpy as np, zlib, struct, subprocess, os
S=2; W,H=390*S,844*S
def hexc(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16) for i in (0,2,4)],np.float32)/255
def save(name,a,q=88):
    a=np.clip(a,0,1); b=(a*255+np.random.default_rng(1).uniform(0,1,a.shape)).clip(0,255).astype(np.uint8) if a.shape[2]==3 else (a*255+.5).astype(np.uint8)
    h,w,c=b.shape; raw=np.concatenate([np.zeros((h,1),np.uint8),b.reshape(h,-1)],1).tobytes()
    ch=lambda t,d: struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
    p=f'img/{name}.png'; open(p,'wb').write(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2 if c==3 else 6,0,0,0))+ch(b'IDAT',zlib.compress(raw,3))+ch(b'IEND',b''))
    subprocess.run(['cwebp','-quiet','-q',str(q),'-alpha_q','95',p,'-o',f'img/{name}.webp'],check=True); print(name,os.path.getsize(f'img/{name}.webp')//1024,'KB')
def blur(a,s):
    if s<=0: return a
    p=int(s*3)+1; ex=a.ndim==3
    b=np.pad(a,((p,p),(p,p))+(((0,0),) if ex else ()),mode='edge'); h,w=b.shape[:2]
    fy=np.fft.fftfreq(h)[:,None]; fx=np.fft.rfftfreq(w)[None]; g=np.exp(-2*(np.pi*s)**2*(fx**2+fy**2))
    if ex: g=g[...,None]
    r=np.fft.irfft2(np.fft.rfft2(b,axes=(0,1))*g,s=(h,w),axes=(0,1)); return r[p:-p,p:-p].astype(np.float32)
def noise(h,w,s,seed):
    n=blur(np.random.default_rng(seed).normal(size=(h,w)).astype(np.float32),s); n-=n.mean(); return n/n.std()
def grid(h=H,w=W): y,x=np.mgrid[0:h,0:w].astype(np.float32); return x,y
def sample(a,x,y):
    h,w=a.shape[:2]; x=np.clip(x,0,w-1.001); y=np.clip(y,0,h-1.001); x0=x.astype(int); y0=y.astype(int); fx=(x-x0); fy=(y-y0)
    if a.ndim==3: fx=fx[...,None]; fy=fy[...,None]
    return (a[y0,x0]*(1-fx)+a[y0,x0+1]*fx)*(1-fy)+(a[y0+1,x0]*(1-fx)+a[y0+1,x0+1]*fx)*fy
def rr(x,y,bx,by,bw,bh,r):
    qx=np.abs(x-(bx+bw/2))-bw/2+r; qy=np.abs(y-(by+bh/2))-bh/2+r
    return np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-r
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def ramp(t,stops):
    t=np.clip(t,0,1); ks=[k for k,_ in stops]; cs=np.array([hexc(c) for _,c in stops]); return np.stack([np.interp(t,ks,cs[:,i]) for i in range(3)],-1).astype(np.float32)
def poly_sd(x,y,pts):
    """signed distance to a closed polygon, negative inside"""
    d=np.full(x.shape,1e9,np.float32); ins=np.zeros(x.shape,bool); n=len(pts)
    for i in range(n):
        (ax,ay),(bx,by)=pts[i],pts[(i+1)%n]; ex,ey=bx-ax,by-ay; wx,wy=x-ax,y-ay
        t=np.clip((wx*ex+wy*ey)/(ex*ex+ey*ey+1e-9),0,1); d=np.minimum(d,np.hypot(wx-ex*t,wy-ey*t))
        c=((ay>y)!=(by>y)); ins^=c&(x<(ex)*(y-ay)/((ey) if ey else 1e-9)+ax)
    return np.where(ins,-d,d)
