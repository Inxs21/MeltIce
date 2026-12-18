from PIL import Image, ImageDraw, ImageFilter, ImageChops
import numpy as np
SS=4
def octo(w,h,c,inset):
    i=inset; c=max(2,c-inset*0.45)
    return [(i+c,i),(w-i-c,i),(w-i,i+c),(w-i,h-i-c),(w-i-c,h-i),(i+c,h-i),(i,h-i-c),(i,i+c)]
def mask(w,h,c,inset):
    m=Image.new('L',(w*SS,h*SS),0)
    ImageDraw.Draw(m).polygon([(x*SS,y*SS) for x,y in octo(w,h,c,inset)],fill=255)
    return m
def vgrad(w,h,top,bot):
    t=np.linspace(0,1,h*SS)[:,None,None]
    a=np.array(top)[None,None,:]*(1-t)+np.array(bot)[None,None,:]*t
    return Image.fromarray(np.repeat(a,w*SS,1).astype(np.uint8),'RGB').convert('RGBA')
def layer(base,img,m):
    base.paste(img,(0,0),m); return base
def frame(name,w,h,c,outline,bevTop,bevBot,line,inTop,inBot,gloss=0.16,bev=6):
    img=Image.new('RGBA',(w*SS,h*SS),(0,0,0,0))
    layer(img,vgrad(w,h,outline,outline),mask(w,h,c,0))
    layer(img,vgrad(w,h,bevTop,bevBot),mask(w,h,c,3))
    # facet highlight on the upper bevel
    hl=Image.new('RGBA',(w*SS,h*SS),(255,255,255,0))
    hm=ImageChops.subtract(mask(w,h,c,4),mask(w,h,c,6))
    top=Image.new('L',(w*SS,h*SS),0);ImageDraw.Draw(top).rectangle([0,0,w*SS,int(h*SS*0.45)],fill=200)
    hm=ImageChops.multiply(hm,top)
    layer(img,Image.new('RGBA',(w*SS,h*SS),(255,255,255,255)),hm)
    layer(img,vgrad(w,h,line,line),mask(w,h,c,3+bev))
    layer(img,vgrad(w,h,inTop,inBot),mask(w,h,c,3+bev+2))
    # gloss over the top half of the pane
    t=np.clip(1-np.linspace(0,1,h*SS)/0.55,0,1)**1.4*255*gloss
    g=Image.fromarray(np.repeat(t[:,None],w*SS,1).astype(np.uint8),'L')
    g=ImageChops.multiply(g,mask(w,h,c,3+bev+2))
    layer(img,Image.new('RGBA',(w*SS,h*SS),(255,255,255,255)),g)
    img=img.resize((w,h),Image.LANCZOS); img.save(name+'.png'); return img
def glow(name,w,h,c,color,blur=7,pad=14):
    W,H=w+pad*2,h+pad*2
    m=Image.new('L',(W,H),0)
    ImageDraw.Draw(m).polygon([(x+pad,y+pad) for x,y in octo(w,h,c,0)],fill=255)
    m=m.filter(ImageFilter.GaussianBlur(blur))
    hole=Image.new('L',(W,H),0);ImageDraw.Draw(hole).polygon([(x+pad,y+pad) for x,y in octo(w,h,c,4)],fill=255)
    m=ImageChops.subtract(m,hole)
    out=Image.new('RGBA',(W,H),color+(0,));out.putalpha(m);out.save(name+'.png')
# nav button: deep blue pane, bright cyan bevel
frame('nav',400,124,30,(10,28,78),(170,240,255),(40,140,236),(16,62,160),(52,136,238),(18,70,190))
glow('navglow',400,124,30,(150,240,255))
# zone card: navy pane inside the same bevel
frame('card',600,170,30,(10,28,78),(140,226,255),(36,120,220),(14,50,130),(26,72,160),(12,34,96),gloss=0.08,bev=5)
o=Image.new('RGBA',(600,320),(255,0,255,255))
for i,n in enumerate(['nav','card']):
    im=Image.open(n+'.png');o.alpha_composite(im,(0,i*140))
o.save('frames_prev.png')
