import numpy as np
from PIL import Image
OUT='/home/shoemoney/.t3/projects/5-6skate/game/assets/tex/look/'
N=512
rng=np.random.default_rng(7)
def vnoise(f):
    g=rng.random((f,f))
    x=np.arange(N)*f/N
    i=x.astype(int); t=x-i; t=t*t*(3-2*t)
    j=(i+1)%f
    a=g[i][:,i]; b=g[i][:,j]; c=g[j][:,i]; d=g[j][:,j]
    return (a*(1-t)+b*t)*(1-t[:,None])+(c*(1-t)+d*t)*t[:,None]
def fbm(f,octs,gain=0.55):
    s=0; amp=1; tot=0
    for o in range(octs):
        s=s+vnoise(f<<o)*amp; tot+=amp; amp*=gain
    s=s/tot
    return (s-s.min())/(s.max()-s.min())
def voronoi(cells,warp=0.0):
    pts=(np.stack(np.meshgrid(np.arange(cells),np.arange(cells),indexing='xy'),-1)+rng.random((cells,cells,2)))/cells
    y,x=np.mgrid[0:N,0:N]/N
    if warp:
        x=x+(fbm(8,4)-0.5)*warp; y=y+(fbm(8,4)-0.5)*warp
    f1=np.full((N,N),9.0); f2=np.full((N,N),9.0); idx=np.zeros((N,N),int)
    cx=np.floor(x*cells).astype(int); cy=np.floor(y*cells).astype(int)
    for dy in (-1,0,1):
        for dx in (-1,0,1):
            ix=cx+dx; iy=cy+dy
            p=pts[iy%cells, ix%cells]
            px=p[...,0]+(ix//cells); py=p[...,1]+(iy//cells)
            d=np.hypot(x-px,y-py)*cells
            m=d<f1
            f2=np.where(m,f1,np.minimum(f2,d)); idx=np.where(m,(iy%cells)*cells+ix%cells,idx); f1=np.minimum(f1,d)
    return f1,f2,idx
def save(name,arr):
    Image.fromarray((np.clip(arr,0,1)*255+0.5).astype(np.uint8)).save(OUT+name)
def normal(h,s):
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*s; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*s
    n=np.stack([-dx,-dy,np.ones_like(h)],-1); n/=np.linalg.norm(n,axis=-1,keepdims=True)
    return n*0.5+0.5
# noise: r low fbm, g mid fbm, b speckle, a cracks (thin voronoi edges, broken up)
f1,f2,_=voronoi(7,0.09)
crack=np.clip(1-(f2-f1)/0.035,0,1)*np.clip((fbm(6,3)-0.45)*4,0,1)
save('noise.png',np.stack([fbm(4,6),fbm(16,5),fbm(128,2),crack],-1))
# aggregate: small stones
f1,f2,idx=voronoi(72,0.01)
sz=rng.random(72*72)
stone=np.clip((f2-f1)*1.8,0,1)**0.6*(0.35+0.65*sz[idx])
h=stone*0.8+fbm(64,3)*0.4
n=normal(h,2.2)
save('agg_n.png',np.concatenate([n[...,:2],np.clip(h,0,1)[...,None]],-1))
# soft surface (trowel / paint / plaster)
h=fbm(8,6,0.6)
n=normal(h,7.0)
save('soft_n.png',np.concatenate([n[...,:2],h[...,None]],-1))
