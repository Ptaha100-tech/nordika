"""Жители и рейд-боссы из листов нейросети: python3 npc_boss_art.py <лист_боссов> <лист_жителей> <client/art/units>"""
import sys, os
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import import_ai as I

BOSS = {23: 5, 24: 0, 25: 1, 26: 4, 27: 2, 28: 6, 29: 3}      # номер монстра: фигура на листе (порядок cut)
# номер жителя: (фигура на листе жителей, сдвиг цвета, отзеркалить)
NPC = {17: (0, 0, 0), 18: (0, 150, 0), 19: (1, 0, 0), 20: (2, 0, 0), 21: (9, 0, 0), 22: (8, 0, 0), 23: (11, 0, 0),
       32: (15, 0, 0), 33: (13, 0, 0), 34: (3, 0, 0), 42: (15, 150, 1), 43: (16, 150, 0), 44: (3, 150, 1), 52: (17, 0, 0), 53: (10, 0, 0), 54: (1, 40, 1), 64: (2, 25, 1)}

def run(boss_path, npc_path, out):
    im = I.load(boss_path); a, bg, dist, objs = I.cut(im, thr=30, min_area=4000, attach=60)
    assert len(objs) == 7, len(objs)
    for tpl, i in BOSS.items():
        sl, comp = objs[i]; I.sprite(a, bg, dist, sl, comp, 192, fill=0.95).save(os.path.join(out, 'm_%d.png' % tpl))
    im = I.load(npc_path); a, bg, dist, objs = I.cut(im, thr=30, min_area=2500, attach=22)
    assert len(objs) == 18, len(objs)
    for tpl, (i, hue, flip) in NPC.items():
        sl, comp = objs[i]; s = I.sprite(a, bg, dist, sl, comp, 128, fill=0.92)
        if hue: s = I.hue_shift(s, hue, 1.0, 1.0)
        if flip: s = s.transpose(Image.FLIP_LEFT_RIGHT)
        s.save(os.path.join(out, 'n_%d.png' % tpl))

if __name__ == '__main__': run(*sys.argv[1:4])
