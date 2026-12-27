from paper import *
WINE='#6f1730'; LET='#fbf1f0'
def seal(name,z,heart=True,seed=3):
    N=int(z*3); x,y=np.mgrid[0:N,0:N][::-1].astype(np.float32); c=N/2; R=N*.43; th=np.arctan2(y-c,x-c); d=np.hypot(x-c,y-c)
    rg=np.random.default_rng(seed); rad=R*np.ones_like(d)
    for k in range(2,9): rad+=R*.032*rg.normal()*np.cos(k*th+rg.uniform(0,6.3))
    sd=d-rad; t=np.clip(-sd/(R*.20),0,1); h=np.sqrt(1-(1-t)**2)*R*.20
    ri=R*.70; h-=ss(3,-3,(d-ri)*180/N)*R*.13*(1 if heart else .55)
    if heart:
        hx,hy=(x-c)/(R*.40),(c-y)/(R*.40)+.02; f=(hx**2+(hy*1.05+.12-np.abs(hx)**.75*.62)**2)  # heart field
        hd=np.sqrt(f)-.86; h+=ss(.16,-.16,hd)*R*.13
    h+=noise(N,N,N*.02,seed+4)*R*.006+noise(N,N,N*.07,seed+7)*R*.012
    h=blur(h.astype(np.float32),N*.007); gy,gx=np.gradient(h); nz=1/np.sqrt(1+(gx**2+gy**2)*2.2); nx,ny=-gx*1.5*nz,-gy*1.5*nz
    L=np.array([-.5,-.65,.57]); hv=L+np.array([0,0,1]); hv/=np.linalg.norm(hv); dif=np.clip(nx*L[0]+ny*L[1]+nz*L[2],0,1); sp=np.clip(nx*hv[0]+ny*hv[1]+nz*hv[2],0,1)
    col=hexc('#b3122f')*(.30+1.02*dif[...,None])+(sp**38*.55+sp**9*.10)[...,None]*np.array([1,.86,.84])
    m=np.clip(.5-sd,0,1); sh=blur(np.roll(m,int(N*.03),0),N*.025)*.5; a=m+sh*(1-m); rgb=col*m[...,None]/np.maximum(a,1e-4)[...,None]
    save(name,np.dstack([rgb,a]).astype(np.float32),92)
def main():
    # the inside of the envelope, with a printed liner; seen above and around the letter
    e=Sheet(390,844,WINE,1,.03); x,y=e.x,e.y
    li=Sheet(390,844,'#8d2742',2,.02); u=(x+y)/40; v=(x-y)/40
    lat=np.minimum(np.abs(u-np.round(u)),np.abs(v-np.round(v)))*40/1.414
    gx,gy=((np.floor(u)+.5)+(np.floor(v)+.5))*20,((np.floor(u)+.5)-(np.floor(v)+.5))*20
    hx,hy=(x-gx)/3.6,(gy-y)/3.6; hh=hx**2+(hy*1.1+.15-np.abs(hx)**.75*.6)**2
    ink=np.clip((1-hh)*2.4,0,1)*.34*ss(118,190,y)
    li.rgb=li.rgb*(1-ink[...,None])+hexc('#d98a9a')*ink[...,None]
    li.rgb*=(1-.34*np.exp(-np.minimum(x,390-x)/16)-.18*np.exp(-y/60))[...,None]; e.rgb=li.rgb; e.save('letter-page',True)
    # the letter: deckled top edge, two soft folds
    c=Sheet(390,740); x,y=c.x,c.y; fold=1-.050*np.exp(-((y-206)/2.2)**2)+.03*np.exp(-((y-211)/5)**2)-.025*np.exp(-np.clip(206-y,0,None)/26)*(y<206)-.045*np.exp(-((y-484)/2.2)**2)+.03*np.exp(-((y-489)/5)**2)-.022*np.exp(-np.clip(484-y,0,None)/26)*(y<484)
    c.lay(12+torn(x,4,1.25)-y,LET,7,.42,.008,.05,fold.astype(np.float32)); c.save('letter-sheet')
    # the front pocket it slides out of
    p=Sheet(390,150); x,y=p.x,p.y; edge=26+np.clip(1-np.abs(x-195)/195,0,1)*26; edge=blur(edge,7*S)
    p.lay(edge-y,WINE,8,.5,.028,.22); p.lay(np.abs(y-edge-5)-.45,'#a8475f',0.01,0,.0,0); p.save('letter-pocket')
    # the closed flap over a chat, and its paper
    b=Sheet(390,844,LET,6,.008); x,y=b.x,b.y; edge=108+blur((np.clip(1-np.abs(x-195)/195,0,1)*40).astype(np.float32),5*S)
    b.lay(y-edge,WINE,9,.42,.028,.2); b.lay(np.abs(y-edge+5)-.45,'#a8475f',0.01,0,0,0)
    b.lay((774+torn(x,14,1.1))-y,'#f6dfe0',5,.25,.014,.05); b.save('letter-chat',True)
    seal('seal',64); seal('drop',30,False,8)
main()
