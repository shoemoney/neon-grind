from pathlib import Path
import numpy as np
from PIL import Image
ASSETS=Path(__file__).resolve().parents[1]/'assets'
OUT=str(ASSETS/'tex/look')+'/'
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

# ground detail: R wheel / tyre marks, G gum and spots, B paint flecks, A fine cracks
from PIL import ImageDraw, ImageFont, ImageFilter
M=1024
def layer(draw_fn,blur):
    im=Image.new('L',(M,M),0); d=ImageDraw.Draw(im); draw_fn(d); 
    return np.asarray(im.filter(ImageFilter.GaussianBlur(blur))).astype(float)/255
def wrap(d,fn,x,y):
    for ox in (-M,0,M):
        for oy in (-M,0,M): fn(x+ox,y+oy)
def marks(d):
    for _ in range(46):
        x,y=rng.random(2)*M; r=rng.uniform(90,420); a=rng.uniform(0,360); span=rng.uniform(14,60); w=int(rng.integers(3,9)); v=int(rng.integers(90,235))
        twin=rng.random()<0.45
        def f(px,py):
            d.arc([px-r,py-r,px+r,py+r],a,a+span,fill=v,width=w)
            if twin: d.arc([px-r-26,py-r-26,px+r+26,py+r+26],a,a+span,fill=v,width=w)
        wrap(d,f,x,y)
def gum(d):
    for _ in range(170):
        x,y=rng.random(2)*M; r=rng.uniform(3,11) if rng.random()<0.94 else rng.uniform(14,30); v=int(rng.integers(130,255))
        wrap(d,lambda px,py:d.ellipse([px-r,py-r*rng.uniform(0.7,1.0),px+r,py+r*rng.uniform(0.7,1.0)],fill=v),x,y)
def flecks(d):
    for _ in range(900):
        x,y=rng.random(2)*M; pts=[(x+rng.uniform(-9,9),y+rng.uniform(-9,9)) for i in range(4)]
        d.polygon(pts,fill=int(rng.integers(60,255)))
def cracks(d):
    def walk(x,y,a,n,w):
        for i in range(n):
            a+=rng.uniform(-0.55,0.55); nx=x+np.cos(a)*11; ny=y+np.sin(a)*11
            for ox in (-M,0,M):
                for oy in (-M,0,M): d.line([x+ox,y+oy,nx+ox,ny+oy],fill=230,width=w)
            x,y=nx,ny
            if w>1 and rng.random()<0.09: walk(x,y,a+rng.choice([-1,1])*1.1,n//3,1)
    for _ in range(14):
        walk(rng.random()*M,rng.random()*M,rng.random()*6.28,int(rng.integers(14,55)),2)
det=np.stack([layer(marks,1.2),layer(gum,0.7),layer(flecks,0.5),layer(cracks,0.6)],-1)
save('detail.png',det)

# a bill for the cash burst
bill=Image.new('RGB',(256,120),(54,150,88)); d=ImageDraw.Draw(bill)
d.rectangle([6,6,249,113],outline=(190,235,190),width=5); d.ellipse([86,18,170,102],fill=(176,222,172))
f=ImageFont.truetype(str(ASSETS/'fonts/ChakraPetch-Bold.ttf'),76)
d.text((128,58),'$',font=f,fill=(28,92,52),anchor='mm')
for x in (34,222): d.text((x,60),'$',font=ImageFont.truetype(f.path,34),fill=(190,235,190),anchor='mm')
bill.save(OUT+'bill.png')
