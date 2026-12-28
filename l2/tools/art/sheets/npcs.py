import sys; sys.path.insert(0,'/tmp/ni')
from lib import *
OUT='/home/claude/nordika/l2/client/art/units/'
# лист: (колонок, рядов, порог, {tpl: (ряд, колонка)})
SH={
1:(4,3,26,{30:(0,3),40:(0,2),50:(1,2),60:(1,0),190:(0,0),200:(2,0),210:(2,3),220:(1,3),230:(0,1),240:(1,1),250:(2,2)}),
2:(4,3,26,{31:(0,1),41:(0,0),51:(1,1),61:(1,2),191:(0,2),201:(2,0),211:(0,3),221:(1,3),231:(1,0),241:(2,1),251:(2,2)}),
3:(4,2,18,{62:(1,2),192:(0,1),202:(1,0),212:(0,2),222:(0,0),232:(0,3),242:(1,1),252:(1,3)}),
4:(4,3,26,{63:(1,1),193:(0,1),203:(0,0),213:(0,3),223:(1,0),233:(0,2),243:(1,2),253:(1,3)}),
5:(4,2,18,{194:(0,1),204:(0,2),214:(0,0),224:(0,3),234:(1,3),244:(1,2),254:(1,0)}),
}
import os
dbg=[]
for sh,(cols,rows,thr,m) in SH.items():
    bg=bgc(sheet(sh))
    for tpl,(r,c) in m.items():
        sub=cell(sh,cols,rows,r,c,pad=8)
        im=keyed(sub,bg,thr=thr)
        o=fit(im,128,128,fill=0.98,foot=3)
        o.save(OUT+f'n_{tpl}.png'); dbg.append((tpl,o))
W=Image.new('RGBA',(130*10,130*((len(dbg)+9)//10)),(60,90,60,255))
for k,(t,o) in enumerate(dbg): W.alpha_composite(o,((k%10)*130,(k//10)*130))
W.convert('RGB').save('/tmp/ni/npcs_check.png'); print(len(dbg))
