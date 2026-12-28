import sys; sys.path.insert(0,'/tmp/ni')
from lib import *
OUT='/home/claude/nordika/l2/client/art/units/'
a=sheet(6); bg=bgc(a); H,W,_=a.shape
d=np.linalg.norm(a-bg,axis=-1)
fg=ndi.binary_closing(ndi.binary_opening(d>24,iterations=2),iterations=6)
lab,n=ndi.label(fg); sz=ndi.sum(fg,lab,range(1,n+1))
objs=[(k+1,sl) for k,(s,sl) in enumerate(zip(sz,ndi.find_objects(lab))) if s>60000]
print(len(objs),[ (sl[0].start,sl[0].stop,sl[1].start,sl[1].stop) for k,sl in objs])
objs.sort(key=lambda o:(o[1][0].start//1200,o[1][1].start))
names=['wolf','swamp','ice','abbey','mine','burn','abyss','exit']
res={}
for (k,sl),nm in zip(objs,names):
    y0,y1,x0,x1=sl[0].start-6,sl[0].stop+6,sl[1].start-6,sl[1].stop+6
    y0=max(y0,0);x0=max(x0,0)
    sub=a[y0:y1,x0:x1]; m=(lab[y0:y1,x0:x1]==k)
    if nm=='exit': m[max(0,2340-y0):]=False
    m=ndi.binary_fill_holes(m)
    dd=d[y0:y1,x0:x1]
    al=np.clip((dd-10)/24,0,1)*ndi.binary_dilation(m,iterations=3)
    if nm=='exit': al[max(0,2340-y0):]=0
    al=np.where(ndi.binary_erosion(m,iterations=2),1.0,al)
    res[nm]=fit(Image.fromarray(np.dstack([sub,al*255]).clip(0,255).astype(np.uint8),'RGBA'),128,128,fill=0.98,foot=3)
m={401:'wolf',402:'swamp',403:'ice',22:'abbey',405:'mine',406:'burn',407:'abyss'}
for t,nm in m.items(): res[nm].save(OUT+f'n_{t}.png')
for t in (23,411,412,413,414,415,416,417): res['exit'].save(OUT+f'n_{t}.png')
Wd=Image.new('RGBA',(130*8,130),(60,90,60,255))
for k,nm in enumerate(names): Wd.alpha_composite(res[nm],(k*130,0))
Wd.convert('RGB').save('/tmp/ni/gates_check.png')
