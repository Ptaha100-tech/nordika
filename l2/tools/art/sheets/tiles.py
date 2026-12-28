import sys; sys.path.insert(0,'/tmp/ni')
from lib import *
OUT='/home/claude/nordika/l2/client/art/world/'
def seamless(img):
    a=np.asarray(img.convert('RGB')).astype(np.float32); n=a.shape[0]
    sh=np.roll(np.roll(a,n//2,0),n//2,1)
    x=np.linspace(0,1,n); r=1-np.abs(2*x-1); r=np.clip(r*2.2,0,1); r=r*r*(3-2*r)
    m=(r[:,None]*r[None,:])[...,None]
    return Image.fromarray((a*m+sh*(1-m)).clip(0,255).astype(np.uint8))
def crop_tile(i,r,c,out,inset=0.1):
    a=sheet(i); H,W,_=a.shape; cw=W/4; ch=H/2
    x0=c*cw; y0=r*ch+(ch-cw)/2
    s=cw*(1-2*inset)
    sub=a[int(y0+cw*inset):int(y0+cw*inset+s), int(x0+cw*inset):int(x0+cw*inset+s)]
    im=Image.fromarray(sub.astype(np.uint8)).resize((out,out),Image.LANCZOS)
    return seamless(im)
names=[(0,0),(0,1),(0,2),(0,3),(1,0),(1,1),(1,2),(1,3)]
prev=[]
for k,(r,c) in enumerate(names,1):
    f=crop_tile(7,r,c,256); f.save(OUT+f'dg_f{k}.png')
    w=crop_tile(8,r,c,128); w.save(OUT+f'dg_w{k}.png')
    prev.append((f,w))
Wd=Image.new('RGB',(8*260,2*260+0),(0,0,0))
for k,(f,w) in enumerate(prev):
    Wd.paste(f.resize((128,128)),(k*130,0)); Wd.paste(w,(k*130,130))
# повтор 2x2 для проверки швов
T=Image.new('RGB',(512*4,512*2))
for k,(f,w) in enumerate(prev):
    t=Image.new('RGB',(512,512))
    for yy in range(2):
        for xx in range(2): t.paste(f,(xx*256,yy*256))
    T.paste(t.resize((256,256)),((k%4)*256,(k//4)*256))
T.crop((0,0,1024,512)).save('/tmp/ni/tiles_check.png')
