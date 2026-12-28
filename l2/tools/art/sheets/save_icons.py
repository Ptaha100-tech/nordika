import sys; sys.path.insert(0,'/tmp/ni')
from PIL import Image
ICON='/home/claude/nordika/l2/client/art/icons/'
def sv(src,dst):
    im=Image.open(f'/tmp/ni/out/{src}.png').convert('RGBA').resize((96,96),Image.LANCZOS); im.save(ICON+dst+'.png')
bm={1:0,2:7,3:3,4:6,5:5,6:13,7:2,8:1,9:17,10:18,11:14,12:4,13:23,14:10,15:20,16:21,17:19,18:22,19:16,20:15,21:9,22:8,23:11,24:12}
for b,i in bm.items(): sv(f'buff_{i}',f'b_{b}')
for i in range(12): sv(f'menu_{i}',f'mn_{i}')
for i in range(7): sv(f'clan_{i}',f'cs_{i+1}')
sv('clan_7','cp_1'); sv('clan_8','cp_2')
