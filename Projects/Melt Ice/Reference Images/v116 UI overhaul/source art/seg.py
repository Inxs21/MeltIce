import sys, colorsys
import numpy as np
from PIL import Image, ImageFilter
from collections import deque
src=sys.argv[1]
im=np.array(Image.open(src).convert('RGBA')).astype(np.float32)
H,W,_=im.shape
rgb=im[...,:3]/255; a=im[...,3]
mx=rgb.max(-1); mn=rgb.min(-1); v=mx; s=np.where(mx>0,(mx-mn)/np.maximum(mx,1e-6),0)
r,g,b=rgb[...,0],rgb[...,1],rgb[...,2]
d=np.maximum(mx-mn,1e-6)
h=np.where(mx==r,((g-b)/d)%6,np.where(mx==g,(b-r)/d+2,(r-g)/d+4))*60
def bgclass(hlo,hhi,smin):
    blue=(h>=hlo)&(h<=hhi)
    bev=(h>=172)&(h<=200)&(s>0.22)&(v>0.75)
    return (a<40) | (blue & (s>smin)) | (blue & (v<0.42) & (s>0.3)) | bev
def run(name,box,seedx,hlo=200,hhi=232,smin=0.42,keepx=None):
    x0,y0,x1,y1=box
    bg=bgclass(hlo,hhi,smin)[y0:y1,x0:x1]
    hh,ww=bg.shape
    seen=np.zeros_like(bg)
    q=deque()
    for y in range(hh):
        for x in (0,ww-1,seedx-x0):
            if 0<=x<ww and bg[y,x] and not seen[y,x]: seen[y,x]=1;q.append((y,x))
    for x in range(ww):
        for y in (0,hh-1):
            if bg[y,x] and not seen[y,x]: seen[y,x]=1;q.append((y,x))
    while q:
        y,x=q.popleft()
        for dy,dx in ((1,0),(-1,0),(0,1),(0,-1)):
            ny,nx=y+dy,x+dx
            if 0<=ny<hh and 0<=nx<ww and bg[ny,nx] and not seen[ny,nx]:
                seen[ny,nx]=1;q.append((ny,nx))
    fg=~seen.astype(bool)
    # components of fg; keep those centred left of keepx
    lab=np.zeros(fg.shape,int);n=0;keep=np.zeros_like(fg);comps=[]
    for y in range(hh):
        for x in range(ww):
            if fg[y,x] and not lab[y,x]:
                n+=1;pts=[(y,x)];lab[y,x]=n;i=0
                while i<len(pts):
                    cy,cx=pts[i];i+=1
                    for dy,dx in ((1,0),(-1,0),(0,1),(0,-1)):
                        ny,nx=cy+dy,cx+dx
                        if 0<=ny<hh and 0<=nx<ww and fg[ny,nx] and not lab[ny,nx]:
                            lab[ny,nx]=n;pts.append((ny,nx))
                xs=[p[1] for p in pts]
                comps.append((len(pts),np.mean(xs),pts))
    big=max(c[0] for c in comps if keepx is None or c[1]<keepx-x0)
    for c in comps:
        if c[0]>=0.06*big and (keepx is None or c[1]<keepx-x0):
            for p in c[2]: keep[p]=1
    alpha=Image.fromarray((keep*255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    crop=Image.fromarray(im[y0:y1,x0:x1].astype(np.uint8))
    crop.putalpha(Image.fromarray(np.minimum(np.array(alpha),im[y0:y1,x0:x1,3].astype(np.uint8))))
    bb=crop.getbbox(); crop=crop.crop(bb)
    w,hgt=crop.size; S=max(w,hgt)+8
    out=Image.new('RGBA',(S,S));out.paste(crop,((S-w)//2,(S-hgt)//2))
    out=out.resize((256,256),Image.LANCZOS); out.save(name+'.png')
    prev=Image.new('RGBA',(256,256),(255,0,255,255));prev.alpha_composite(out);prev.save('prev_'+name+'.png')
import json
for job in json.loads(sys.argv[2]):
    run(**job)
