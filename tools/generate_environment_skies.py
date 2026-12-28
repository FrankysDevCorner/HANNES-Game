"""Generate original seamless equirectangular stylized skies (MIT).
Deterministic spherical noise; no external images or assets.
Requires NumPy, SciPy and Pillow only when regenerating textures.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image

W,H=1536,768
out=Path(__file__).resolve().parents[1]/"hannes_environment"
out.mkdir(exist_ok=True)
lon=(np.arange(W)+.5)/W*2*np.pi-np.pi
lat=np.pi/2-(np.arange(H)+.5)/H*np.pi
l,a=np.meshgrid(lon,lat)
x=np.cos(a)*np.sin(l); y=np.sin(a); z=np.cos(a)*np.cos(l)
def rgb(code): return np.array([int(code[i:i+2],16)/255 for i in (0,2,4)],dtype=np.float32)
def mix(a,b,t): return a*(1-t[...,None])+b*t[...,None]
def noise(seed,scales):
    rng=np.random.default_rng(seed); accum=np.zeros_like(x); total=0.
    for scale,amp in scales:
        grid=rng.random((64,64,64))
        xyz=[(v*scale+32)%64 for v in (x,y,z)]
        accum+=amp*map_coordinates(grid,xyz,order=1,mode="grid-wrap")
        total+=amp
    return accum/total
n=noise(181,[(4,1),(8,.7),(16,.4),(30,.22),(54,.12)])
detail=noise(91,[(7,1),(15,.5),(27,.26)])
def smooth(lo,hi,v):
    u=np.clip((v-lo)/(hi-lo),0,1); return u*u*(3-2*u)
def arc(longitude,latitude):
    lon,lat=np.radians([longitude,latitude])
    return np.sin(lat)*y+np.cos(lat)*(np.sin(lon)*x+np.cos(lon)*z)
def stars(img,seed=8,count=1800):
    rng=np.random.default_rng(seed)
    px=rng.integers(0,W,count); py=np.arccos(rng.random(count)*.98+.01)/np.pi*H
    py=py.astype(int)
    points=np.zeros((H,W),np.float32)
    np.maximum.at(points,(py,px),rng.uniform(.1,.85,count))
    glow=gaussian_filter(points,.85,mode=('nearest','wrap'))*.8
    st=(points+glow)*smooth(.02,.18,y)
    return np.clip(img+st[...,None]*np.array([.78,.86,1.]),0,1)
def moon(img,longitude,latitude,radius,color):
    d=np.arccos(np.clip(arc(longitude,latitude),-1,1))
    r=np.radians(radius)
    halo=np.exp(-((d/r)/2.9)**2)*.08
    img=np.clip(img+halo[...,None]*rgb(color),0,1)
    disc=1-smooth(r-.002,r+.002,d)
    shade=np.clip(.92+.17*(detail-.5),0,1)
    return mix(img,rgb(color)*shade[...,None],disc)
def sky(name,top,horizon,bottom,cloud,shade,threshold,brightness,night=False,alien=False):
    height=np.clip(y,0,1)
    img=mix(rgb(horizon),rgb(top),height**.56)
    img=mix(img,rgb(bottom),smooth(0,.8,-y))
    if name=="golden":
        warmth=np.exp(-((y-.03)/.32)**2)*(.25+.55*np.maximum(arc(-75,8),0)**3)
        img=mix(img,rgb("ffb36b"),warmth)
    if night or alien:
        img=stars(img,11 if night else 72,2200 if night else 1300)
    # Layered spherical noise creates seamless irregular cloud formations.
    density=smooth(threshold,threshold+.14,n)
    mask=density*smooth(-.015,.10,y)*(1-smooth(.79,.99,y)*.45)
    if night: mask*=.42
    lit=smooth(.40,.64,detail)
    cl=mix(rgb(shade),rgb(cloud),lit)
    # distant clouds soften toward the horizon
    cl=mix(cl,rgb(horizon),1-smooth(.01,.25,y))
    img=mix(img,cl,mask*brightness)
    if night: img=moon(img,43,38,3.8,"cddcf1")
    if alien:
        img=moon(img,-62,36,7.5,"ecc8de")
        img=moon(img,-39,56,2.1,"abc8ff")
    # Restrict the horizon seam automatically by spherical coordinates.
    image=Image.fromarray(np.uint8(np.clip(img,0,1)*255+.5),'RGB')
    image.save(out/(name+".jpg"),quality=92,subsampling=0,optimize=True)
    print(name,image.size)
sky("cloudy","3777b4","b9d1de","536a75","fff5e3","9aaebd",.47,.93)
sky("golden","4c588d","f6ad75","58404c","ffdea3","a06068",.46,.86)
sky("overcast","687c91","c4cbd0","5b6670","d9dce1","6a7785",.37,.99)
sky("night","07122b","28344c","101a2b","344761","172239",.47,.67,night=True)
sky("alien","271758","b977a4","422e58","e7a9c5","685591",.47,.93,alien=True)
