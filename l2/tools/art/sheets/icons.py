import sys; sys.path.insert(0,'/tmp/ni')
from lib import *
import os
ICON='/home/claude/nordika/l2/client/art/icons/'
def tile(im,size,fill=0.98):
    return fit(im,size,size,fill=fill,foot=0)
def contact(ims,cols,name,cell=100,bgc=(70,70,80,255)):
    W=Image.new('RGBA',(cell*cols,cell*((len(ims)+cols-1)//cols)),bgc)
    for k,im in enumerate(ims):
        im=im.resize((cell-4,cell-4)); W.alpha_composite(im,((k%cols)*cell+2,(k//cols)*cell+2))
    W.convert('RGB').save(name)
if __name__=='__main__':
    for sh,minarea,cols,nm in [(10,20000,4,'menu'),(11,20000,3,'clan'),(14,10000,6,'buff')]:
        a,d,lab,objs=comps(sh,minarea=minarea)
        objs=order(objs)
        ims=[tile(extract(a,d,lab,k,sl),128) for k,sl in objs]
        for n,im in enumerate(ims): im.save(f'/tmp/ni/out/{nm}_{n}.png')
        contact(ims,cols,f'/tmp/ni/{nm}_check.png')
        print(nm,len(ims))
