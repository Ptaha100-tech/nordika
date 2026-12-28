import numpy as np
from PIL import Image
from scipy import ndimage as ndi
A='/mnt/user-data/attachments/e743fb1d-b888-510d-8c00-d5ec83c9df62/'
S=['56c1aad6','6b3d09e0','c53566e7','2ee85b97','7261b46a','ffe24a8b','38e4d3a4','98be5f80','44e6d81f','f93268cd','09d5025b','25a4ccb2','98eadf99','1342b140']
_c={}
def sheet(i):
    if i not in _c: _c[i]=np.asarray(Image.open(A+S[i-1]+'-image.jpg').convert('RGB')).astype(np.float32)
    return _c[i]
def bgc(a):
    ring=np.concatenate([a[:20].reshape(-1,3),a[-20:].reshape(-1,3),a[:,:20].reshape(-1,3),a[:,-20:].reshape(-1,3)])
    return np.median(ring,0)
def cell(i,cols,rows,r,c,pad=0,bottom=1.0):
    a=sheet(i); H,W,_=a.shape; ch=H/rows; cw=W/cols
    y0=int(r*ch)+pad; y1=int(r*ch+ch*bottom)-pad; x0=int(c*cw)+pad; x1=int((c+1)*cw)-pad
    return a[y0:y1,x0:x1]
def keyed(sub,bg,thr=26,min_frac=0.02,attach=60,soft=22):
    d=np.linalg.norm(sub-bg,axis=-1)
    fg=ndi.binary_opening(d>thr,iterations=1)
    fg=ndi.binary_closing(fg,iterations=2)
    lab,n=ndi.label(fg)
    if n==0: return None
    sz=ndi.sum(fg,lab,range(1,n+1)); mx=sz.max()
    edge=set(np.unique(np.concatenate([lab[0],lab[-1],lab[:,0],lab[:,-1]])))-{0}
    top=int(np.argmax(sz))+1
    big=[k+1 for k,s in enumerate(sz) if s>=mx*0.12 and (k+1 not in edge or k+1==top or s>=mx*0.5)]
    fg=fg&~np.isin(lab,[e for e in edge if e!=top and sz[e-1]<mx*0.5])
    keep=np.isin(lab,big)
    dist,idx=ndi.distance_transform_edt(~keep,return_indices=True)
    near=lab[idx[0],idx[1]]
    own=fg&(dist<=attach)&(sz[near-1]>=mx*0.003)
    own|=keep
    solid=ndi.binary_fill_holes(own)
    al=np.clip((d-thr*0.5)/soft,0,1)
    al=np.where(solid,1.0,0.0)*np.where(ndi.binary_erosion(solid,iterations=2),1.0,al)
    al=np.where(ndi.binary_dilation(solid,iterations=2),al,0)
    rgba=np.dstack([sub,al*255]).clip(0,255).astype(np.uint8)
    return Image.fromarray(rgba,'RGBA')
def fit(im,w,h,fill=0.97,foot=2):
    bb=im.getchannel('A').point(lambda v:255 if v>24 else 0).getbbox()
    im=im.crop(bb)
    s=min(w*fill/im.width,(h-foot)*fill/im.height)
    im=im.resize((max(1,round(im.width*s)),max(1,round(im.height*s))),Image.LANCZOS)
    o=Image.new('RGBA',(w,h),(0,0,0,0))
    o.alpha_composite(im,((w-im.width)//2,h-foot-im.height))
    return o

def comps(i,thr=24,close=6,minarea=20000,rowh=None,attach=0):
    """Список (имя-индекс, RGBA-изображение вырезанного объекта) по порядку: строки сверху вниз, слева направо."""
    a=sheet(i); bg=bgc(a); d=np.linalg.norm(a-bg,axis=-1)
    fg=ndi.binary_closing(ndi.binary_opening(d>thr,iterations=2),iterations=close)
    lab,n=ndi.label(fg); sz=ndi.sum(fg,lab,range(1,n+1))
    sls=ndi.find_objects(lab)
    objs=[(k+1,sls[k]) for k in range(n) if sz[k]>=minarea]
    return a,d,lab,objs
def extract(a,d,lab,k,sl,pad=6,thr=24):
    y0=max(sl[0].start-pad,0);y1=sl[0].stop+pad;x0=max(sl[1].start-pad,0);x1=sl[1].stop+pad
    sub=a[y0:y1,x0:x1]; m=ndi.binary_fill_holes(lab[y0:y1,x0:x1]==k)
    dd=d[y0:y1,x0:x1]
    al=np.clip((dd-10)/24,0,1)*ndi.binary_dilation(m,iterations=3)
    al=np.where(ndi.binary_erosion(m,iterations=2),1.0,al)
    return Image.fromarray(np.dstack([sub,al*255]).clip(0,255).astype(np.uint8),'RGBA')
def order(objs,rows=None,gap=120):
    cy=lambda o:(o[1][0].start+o[1][0].stop)/2
    o=sorted(objs,key=cy); groups=[[o[0]]]
    for x in o[1:]:
        if cy(x)-cy(groups[-1][-1])>gap: groups.append([x])
        else: groups[-1].append(x)
    out=[]
    for g in groups: out+=sorted(g,key=lambda z:z[1][1].start)
    return out
