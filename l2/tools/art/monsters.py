"""Спрайты 16 монстров (80x80, смотрят вправо, ноги на y≈72)."""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from common import *

N = 80
def eye(c, x, y, col='#ff4a3a', r=1.8):
    c.glow(x, y, 3, rgb(col, 120)); c.ell(x, y, r, r, rgb(col))

def quad(c, body, belly, x0=14, x1=58, y=44, h=18, legs=True, legc=None):
    legc = legc or shade(body, -0.25)
    if legs:
        for lx in (x0 + 4, x0 + 12, x1 - 12, x1 - 4):
            c.rect(lx - 2, y + 6, lx + 2.5, 70, legc, 1.5)
    c.ell((x0 + x1) / 2, y, (x1 - x0) / 2 + 2, h / 2 + 4, body)
    c.ell((x0 + x1) / 2, y + 4, (x1 - x0) / 2 - 2, h / 2 - 2, belly)

def wolf(ice=False):
    c = Canvas(N, N)
    body = rgb('#cfe6f5') if ice else rgb('#7a7f88'); dark = shade(body, -0.3); belly = shade(body, 0.25)
    c.poly([(14, 38), (2, 24), (8, 22), (20, 34)], body)                       # хвост
    quad(c, body, belly, 14, 54, 44, 16, True, dark)
    c.ell(56, 34, 11, 9, body)                                                 # голова
    c.poly([(60, 34), (76, 40), (74, 45), (58, 44)], shade(body, 0.1))          # морда
    c.ell(76, 41, 2, 2, rgb('#1a1a1a'))
    c.poly([(52, 27), (50, 14), (59, 25)], dark); c.poly([(58, 27), (60, 15), (65, 28)], dark)
    eye(c, 62, 33, '#9ae9ff' if ice else '#ffd24a')
    c.poly([(64, 44), (66, 49), (68, 44)], rgb('#ffffff'))
    c.outline(); return c.done()

def rat():
    c = Canvas(N, N)
    body = rgb('#6b5e4e'); belly = rgb('#a09585')
    c.line([(18, 54), (6, 60), (2, 52)], rgb('#c9a0a0'), 2.4)
    for lx in (26, 38, 48): c.rect(lx - 2, 60, lx + 2, 68, shade(body, -0.25), 1.5)
    c.ell(36, 52, 22, 13, body); c.ell(38, 56, 17, 8, belly)
    c.ell(58, 50, 10, 8, body); c.poly([(62, 48), (76, 54), (62, 58)], shade(body, 0.1)); c.ell(75, 54, 2, 2, rgb('#e87a7a'))
    c.ell(54, 40, 6, 7, rgb('#d9a3a3')); c.ell(54, 40, 3.5, 4.5, rgb('#7a4a4a'))
    eye(c, 63, 48, '#ff3a3a', 1.6)
    c.poly([(64, 57), (65, 62), (67, 57)], rgb('#f4f0dc'))
    c.outline(); return c.done()

def skeleton_archer():
    c = Canvas(N, N)
    bone = rgb('#e8e2c8'); dark = rgb('#b3ab8e')
    for lx in (30, 40): c.rect(lx - 1.5, 52, lx + 1.5, 70, bone, 1); c.rect(lx - 3, 68, lx + 3.5, 72, dark, 1)
    c.rect(26, 34, 44, 54, rgb('#3a3340'), 2)
    for i in range(4): c.rect(28, 36 + i * 4.5, 42, 38 + i * 4.5, bone, 1)
    c.rect(34, 30, 36, 54, dark, 1)
    c.ell(35, 22, 9, 9, bone); c.rect(30, 28, 40, 33, bone, 2)
    c.ell(32, 21, 2.6, 3, rgb('#1a1418')); c.ell(39, 21, 2.6, 3, rgb('#1a1418'))
    eye(c, 39, 21, '#7aff9a', 1.3)
    c.rect(33, 28, 38, 30, rgb('#1a1418'))
    c.line([(44, 40), (60, 38)], bone, 2.2)
    c.arc((52, 18, 76, 62), 270, 90, rgb('#7a5632'), 2.2); c.line([(64, 18), (64, 62)], rgb('#d8d2b8'), 0.8)  # лук
    c.line([(56, 40), (72, 40)], rgb('#a07a4a'), 1.2); c.poly([(72, 38), (76, 40), (72, 42)], rgb('#cfd7e6'))
    c.outline(); return c.done()

def goblin():
    c = Canvas(N, N)
    sk = rgb('#6f8a5a'); st = rgb('#8a8f99')
    for lx in (30, 42): c.rect(lx - 3, 52, lx + 3, 69, shade(st, -0.3), 2)
    c.ell(37, 44, 15, 15, st); c.ell(37, 46, 11, 11, shade(st, 0.18))
    for sx, sy in ((29, 40), (38, 36), (45, 47)): c.poly([(sx, sy), (sx + 3, sy - 6), (sx + 6, sy)], shade(st, -0.35))
    c.ell(38, 27, 11, 10, sk)
    c.poly([(28, 26), (14, 18), (30, 32)], sk); c.poly([(48, 26), (62, 18), (46, 32)], sk)
    eye(c, 34, 26, '#ffd24a', 1.8); eye(c, 43, 26, '#ffd24a', 1.8)
    c.poly([(33, 33), (38, 36), (43, 33)], rgb('#2a1a1a')); c.poly([(34, 33), (35, 37), (37, 33)], rgb('#f4f0dc')); c.poly([(40, 33), (41, 37), (43, 33)], rgb('#f4f0dc'))
    c.ell(54, 46, 5, 5, sk); c.rect(53, 28, 57, 50, rgb('#6a4a2a'), 1.5); c.ell(55, 27, 6, 6, st)  # дубина
    c.outline(); return c.done()

def troll(ice=False, k=1.0):
    c = Canvas(N, N)
    sk = rgb('#8a9aa8') if ice else rgb('#7d7a56'); dk = shade(sk, -0.3)
    for lx in (28, 46): c.rect(lx - 5, 54, lx + 5, 71, dk, 3)
    c.ell(37, 42, 20, 18, sk); c.ell(37, 46, 14, 11, shade(sk, 0.15))
    c.ell(17, 44, 6, 13, sk); c.ell(58, 44, 6, 13, sk); c.ell(18, 57, 6, 5, dk); c.ell(59, 57, 6, 5, dk)
    c.ell(38, 22, 11, 10, sk)
    c.poly([(30, 16), (26, 6), (34, 14)], rgb('#e8e2c8')); c.poly([(44, 16), (50, 6), (42, 14)], rgb('#e8e2c8'))
    eye(c, 34, 21, '#ffd24a', 1.8); eye(c, 43, 21, '#ffd24a', 1.8)
    c.rect(32, 27, 45, 31, rgb('#2a1a1a'), 1); c.poly([(33, 27), (34.5, 24), (36, 27)], rgb('#f4f0dc')); c.poly([(41, 27), (42.5, 24), (44, 27)], rgb('#f4f0dc'))
    if ice:
        for sx in (24, 32, 44, 52): c.poly([(sx, 28), (sx + 3, 14), (sx + 6, 28)], rgb('#d6f2ff'))
    c.outline(); return c.done()

def ogre():
    c = Canvas(N, N)
    sk = rgb('#9a6a4a'); dk = shade(sk, -0.3)
    for lx in (28, 48): c.rect(lx - 5, 55, lx + 5, 71, rgb('#4a3a2a'), 3)
    c.ell(38, 42, 22, 19, sk); c.rect(22, 44, 54, 52, rgb('#5a4430'), 2)
    c.ell(14, 40, 7, 13, sk); c.ell(62, 40, 7, 13, sk)
    c.line([(60, 56), (66, 8)], rgb('#6a4a2a'), 4); c.ell(66, 10, 9, 9, rgb('#7a8088')); c.poly([(62, 4), (66, -2), (70, 4)], rgb('#cfd7e6'))
    c.ell(38, 22, 12, 11, sk)
    c.poly([(30, 14), (25, 3), (35, 12)], rgb('#e8e2c8')); c.poly([(46, 14), (51, 3), (41, 12)], rgb('#e8e2c8'))
    eye(c, 34, 21, '#ff5a3a', 1.9); eye(c, 43, 21, '#ff5a3a', 1.9)
    c.rect(33, 28, 45, 32, rgb('#2a1a1a'), 1)
    c.outline(); return c.done()

def elemental():
    c = Canvas(N, N)
    c.glow(40, 42, 26, (90, 150, 255, 120))
    c.poly([(40, 4), (58, 26), (52, 48), (40, 70), (28, 48), (22, 26)], rgb('#4a6fe0'))
    c.poly([(40, 10), (52, 28), (46, 46), (40, 62), (34, 46), (28, 28)], rgb('#7fa6ff'))
    c.poly([(40, 18), (47, 32), (40, 52), (33, 32)], rgb('#d6e6ff'))
    for a in range(6):
        ang = a * 60 + 20; x = 40 + math.cos(math.radians(ang)) * 26; y = 40 + math.sin(math.radians(ang)) * 20
        c.line([(40 + math.cos(math.radians(ang)) * 14, 40 + math.sin(math.radians(ang)) * 11), (x, y), (x + 4, y - 6)], rgb('#fff6a0'), 1.8)
    eye(c, 36, 32, '#ffffff', 2); eye(c, 45, 32, '#ffffff', 2)
    c.outline(col=(20, 30, 70, 255)); return c.done()

def dark_mage():
    c = Canvas(N, N)
    robe = rgb('#2c2140')
    c.poly([(22, 30), (54, 30), (62, 72), (14, 72)], robe); c.poly([(34, 30), (42, 30), (46, 72), (30, 72)], rgb('#4a3470'))
    c.rect(24, 46, 52, 50, rgb('#8c2d9a'))
    c.poly([(24, 28), (52, 28), (46, 14), (30, 14)], shade(robe, -0.2)); c.ell(38, 24, 9, 9, rgb('#15101c'))
    eye(c, 35, 24, '#e04aff', 1.8); eye(c, 42, 24, '#e04aff', 1.8)
    c.ell(58, 44, 4, 4, rgb('#d9c4a8'))
    c.line([(58, 52), (60, 2)], rgb('#3a2a4a'), 2.6)
    c.glow(60, 6, 10, (200, 60, 255, 170)); c.ell(60, 6, 5.5, 5.5, rgb('#d96cff')); c.ell(59, 5, 2, 2, rgb('#ffffff'))
    c.ell(14, 44, 3, 3, rgb('#e04aff')); c.glow(14, 44, 5, (200, 60, 255, 140))
    c.outline(); return c.done()

def giant():
    c = Canvas(N, N)
    sk = rgb('#bfd9ea'); dk = shade(sk, -0.3)
    for lx in (28, 50): c.rect(lx - 6, 54, lx + 6, 71, dk, 3)
    c.ell(38, 40, 24, 21, sk); c.ell(38, 46, 16, 12, shade(sk, 0.25))
    c.ell(12, 38, 8, 15, sk); c.ell(64, 38, 8, 15, sk)
    for sx in (20, 30, 46, 56): c.poly([(sx, 24), (sx + 3, 10), (sx + 6, 24)], rgb('#e8f6ff'))
    c.ell(38, 20, 13, 12, sk)
    c.rect(26, 10, 50, 15, rgb('#cfe6f5')); c.poly([(26, 10), (30, 2), (34, 10)], rgb('#e8f6ff')); c.poly([(42, 10), (46, 2), (50, 10)], rgb('#e8f6ff'))
    eye(c, 33, 21, '#3a9aff', 2); eye(c, 44, 21, '#3a9aff', 2)
    c.rect(31, 28, 46, 33, rgb('#2a3a4a'), 1)
    c.outline(col=(20, 30, 50, 255)); return c.done()

def yeti():
    c = Canvas(N, N)
    fur = rgb('#f2f6fa'); dk = rgb('#c9d6e2')
    for lx in (28, 48): c.rect(lx - 6, 56, lx + 6, 71, dk, 4)
    c.ell(38, 42, 23, 20, fur)
    for i in range(7): c.poly([(16 + i * 7, 56), (19 + i * 7, 63), (22 + i * 7, 56)], fur)
    c.ell(13, 44, 7, 14, fur); c.ell(63, 44, 7, 14, fur); c.ell(13, 58, 6, 5, dk); c.ell(63, 58, 6, 5, dk)
    c.ell(38, 22, 13, 12, fur); c.ell(40, 26, 8, 6, rgb('#8fa8c4'))
    eye(c, 33, 21, '#2a7aff', 2); eye(c, 44, 21, '#2a7aff', 2)
    c.rect(33, 29, 46, 33, rgb('#2a3a4a'), 1)
    for tx in (35, 42): c.poly([(tx, 30), (tx + 1.5, 36), (tx + 3, 30)], rgb('#ffffff'))
    c.outline(col=(40, 56, 80, 255)); return c.done()

def bone_knight():
    c = Canvas(N, N)
    bone = rgb('#d6d0b8'); metal = rgb('#6e7480'); dark = rgb('#3a3d46')
    for lx in (30, 46): c.rect(lx - 3, 52, lx + 3, 70, bone, 1.5); c.rect(lx - 5, 66, lx + 6, 72, dark, 2)
    c.rect(24, 32, 52, 54, metal, 5); c.rect(28, 36, 48, 46, shade(metal, 0.2), 3)
    c.ell(22, 33, 7, 6, shade(metal, 0.15)); c.ell(54, 33, 7, 6, shade(metal, 0.15))
    c.ell(38, 22, 10, 10, bone)
    c.poly([(26, 20), (38, 6), (50, 20), (50, 12), (38, 2), (26, 12)], metal)
    c.rect(34, 20, 46, 24, rgb('#15101c')); eye(c, 41, 22, '#4affc0', 1.6)
    c.rect(58, 50, 74, 54, bone, 1); c.rect(30, 18, 31, 22, dark)
    c.line([(52, 44), (70, 12)], rgb('#cfd7e6'), 3.6); c.line([(66, 18), (74, 22)], rgb('#6a4a2a'), 3)
    c.rect(12, 34, 26, 56, metal, 3, outline=dark, ow=1); c.line([(19, 36), (19, 54)], rgb('#8c2d2d'), 2.4)  # щит
    c.outline(); return c.done()

def serpent():
    c = Canvas(N, N)
    body = rgb('#7fd0e8'); belly = rgb('#d6f2ff'); dark = rgb('#3a7a96')
    pts = [(8, 68), (18, 60), (30, 66), (44, 58), (56, 46), (60, 34)]
    for i in range(len(pts) - 1):
        c.line([pts[i], pts[i + 1]], dark, 13 - i * 0.8)
    for i in range(len(pts) - 1):
        c.line([pts[i], pts[i + 1]], body, 10 - i * 0.8)
    for i in range(len(pts) - 1):
        c.line([(pts[i][0], pts[i][1] + 2), (pts[i + 1][0], pts[i + 1][1] + 2)], belly, 3)
    c.ell(64, 26, 11, 9, body); c.poly([(68, 24), (78, 28), (68, 32)], shade(body, 0.1))
    for a in range(4): c.poly([(52 + a * 5, 28), (55 + a * 5, 14 - a), (58 + a * 5, 28)], rgb('#d6f2ff'))
    eye(c, 64, 24, '#ff3a6a', 1.8)
    c.line([(77, 30), (80, 34)], rgb('#e04a6a'), 1.2)
    c.outline(); return c.done()

def executioner():
    c = Canvas(N, N)
    for lx in (30, 46): c.rect(lx - 4, 54, lx + 4, 70, rgb('#2a1f1f'), 2)
    c.ell(38, 42, 20, 19, rgb('#5a2a2a')); c.rect(26, 32, 50, 40, rgb('#2a1a1a'), 2)
    c.ell(18, 40, 6, 12, rgb('#4a2020')); c.ell(58, 40, 6, 12, rgb('#4a2020'))
    c.ell(38, 22, 11, 11, rgb('#222026')); c.poly([(26, 24), (38, 4), (50, 24), (44, 28), (32, 28)], rgb('#222026'))
    c.rect(32, 20, 44, 24, rgb('#0a0810')); eye(c, 36, 22, '#ff2a2a', 1.7); eye(c, 42, 22, '#ff2a2a', 1.7)
    c.line([(62, 58), (60, 6)], rgb('#4a3a2a'), 3.4)
    c.poly([(60, 6), (76, 10), (78, 28), (62, 22)], rgb('#b8c0cc')); c.poly([(62, 10), (74, 13), (75, 24), (63, 20)], rgb('#e6ebf2'))
    c.line([(20, 52), (10, 62), (6, 56)], rgb('#6a6a72'), 1.8)
    c.outline(); return c.done()

def ice_guardian():
    c = Canvas(N, N)
    ice = rgb('#8fd0ee'); dk = rgb('#4a8fb4')
    c.glow(40, 40, 24, (150, 220, 255, 90))
    for lx in (28, 48): c.poly([(lx - 7, 54), (lx + 7, 54), (lx + 5, 71), (lx - 5, 71)], dk)
    c.poly([(20, 32), (58, 32), (64, 56), (14, 56)], ice); c.poly([(28, 34), (50, 34), (54, 52), (24, 52)], rgb('#d6f2ff'))
    c.poly([(8, 24), (22, 24), (20, 46), (6, 40)], ice); c.poly([(56, 24), (70, 24), (74, 40), (60, 46)], ice)
    c.poly([(28, 32), (28, 14), (38, 4), (48, 14), (48, 32)], rgb('#b8e4f8'))
    c.poly([(26, 14), (22, -2), (32, 10)], rgb('#e8f6ff')); c.poly([(50, 14), (54, -2), (44, 10)], rgb('#e8f6ff'))
    eye(c, 34, 20, '#ffffff', 2); eye(c, 43, 20, '#ffffff', 2)
    c.rect(36, 36, 40, 52, rgb('#ffffff'))
    c.outline(col=(30, 60, 90, 255)); return c.done()

def royal_guard():
    c = Canvas(N, N)
    gold = rgb('#d8b04a'); steel = rgb('#7a8294'); cape = rgb('#4a2a7a')
    c.poly([(18, 28), (58, 28), (66, 66), (10, 66)], cape)
    for lx in (30, 46): c.rect(lx - 4, 54, lx + 4, 71, steel, 2); c.rect(lx - 5, 64, lx + 5, 70, gold, 2)
    c.rect(22, 30, 54, 56, steel, 5); c.rect(26, 34, 50, 50, shade(steel, 0.18), 3); c.rect(36, 34, 40, 54, gold)
    c.ell(20, 33, 8, 7, gold); c.ell(56, 33, 8, 7, gold)
    c.ell(38, 22, 11, 11, rgb('#e8e2d8'))
    c.poly([(26, 24), (38, 2), (50, 24), (46, 26), (30, 26)], steel); c.poly([(34, 10), (38, -2), (42, 10)], rgb('#c92a3a'))
    c.rect(30, 20, 46, 25, rgb('#15101c')); eye(c, 35, 22, '#ffd24a', 1.6); eye(c, 42, 22, '#ffd24a', 1.6)
    c.line([(62, 66), (62, -2)], rgb('#6a4a2a'), 3); c.poly([(62, -4), (68, 8), (62, 12), (56, 8)], rgb('#e6ebf2'))
    c.rect(8, 36, 22, 58, gold, 4, outline=rgb('#6a4a2a'), ow=1); c.ell(15, 47, 3.5, 3.5, rgb('#c92a3a'))
    c.outline(); return c.done()

def hellhound():
    c = Canvas(N, N)
    body = rgb('#3a2a2a'); dark = shade(body, -0.35); belly = rgb('#6a3a30')
    c.poly([(14, 38), (0, 22), (8, 20), (20, 34)], rgb('#ff7a2a'))
    quad(c, body, belly, 14, 54, 44, 16, True, dark)
    for x in (24, 32, 40, 48):
        c.poly([(x - 4, 36), (x, 24), (x + 4, 36)], rgb('#ff6a1a')); c.poly([(x - 2, 36), (x, 29), (x + 2, 36)], rgb('#ffd24a'))
    c.ell(56, 34, 11, 9, body)
    c.poly([(60, 34), (76, 40), (74, 45), (58, 44)], shade(body, 0.12))
    c.poly([(52, 27), (48, 12), (59, 25)], dark); c.poly([(58, 27), (62, 13), (65, 28)], dark)
    eye(c, 62, 33, '#ffb02a', 2.2)
    c.poly([(64, 44), (66, 49), (68, 44)], rgb('#ffffff')); c.glow(72, 44, 4, rgb('#ff7a2a', 110))
    c.outline(); return c.done()

def lava_golem():
    c = Canvas(N, N)
    rock = rgb('#4a4448'); lava = rgb('#ff7a2a')
    c.rect(16, 36, 62, 70, rock, 6); c.rect(10, 22, 68, 48, rock, 8)
    for lx in (22, 44): c.rect(lx, 56, lx + 16, 72, shade(rock, -0.2), 4)
    c.ell(14, 34, 9, 9, shade(rock, 0.1)); c.ell(64, 34, 9, 9, shade(rock, 0.1))
    c.rect(2, 36, 14, 60, shade(rock, -0.1), 5); c.rect(64, 36, 78, 60, shade(rock, -0.1), 5)
    c.ell(39, 16, 12, 11, shade(rock, 0.15))
    for (x0, y0, x1, y1) in [(22, 28, 34, 40), (46, 26, 56, 36), (30, 44, 50, 62), (18, 54, 26, 66), (54, 48, 62, 64)]:
        c.line([(x0, y0), (x1, y1)], lava, 2.6)
    c.glow(39, 44, 10, rgb('#ff7a2a', 110)); c.ell(39, 44, 5, 5, rgb('#ffd24a'))
    eye(c, 34, 15, '#ffd24a', 2); eye(c, 45, 15, '#ffd24a', 2)
    c.outline(); return c.done()

def fire_elemental():
    c = Canvas(N, N)
    c.glow(38, 42, 30, rgb('#ff5a1a', 90))
    c.poly([(14, 70), (10, 44), (20, 30), (18, 12), (28, 26), (34, 2), (42, 24), (52, 8), (54, 28), (66, 36), (64, 56), (60, 70)], rgb('#e8501a'))
    c.poly([(22, 70), (20, 48), (28, 38), (30, 22), (38, 36), (42, 18), (48, 38), (56, 46), (54, 70)], rgb('#ff8a2a'))
    c.poly([(30, 70), (30, 52), (38, 44), (46, 54), (46, 70)], rgb('#ffd24a'))
    eye(c, 32, 40, '#ffffff', 3); eye(c, 46, 40, '#ffffff', 3)
    c.outline(); return c.done()

def demon_guard():
    c = Canvas(N, N)
    skin = rgb('#a82a2a'); iron = rgb('#3a3640')
    c.poly([(14, 30), (4, 6), (22, 24)], rgb('#5a1a1a')); c.poly([(62, 30), (74, 6), (56, 24)], rgb('#5a1a1a'))
    for lx in (28, 44): c.rect(lx - 4, 54, lx + 5, 71, iron, 2)
    c.rect(20, 30, 54, 58, skin, 6); c.rect(24, 34, 50, 52, iron, 4); c.rect(34, 34, 40, 56, rgb('#ff7a2a'))
    c.ell(18, 34, 8, 7, iron); c.ell(56, 34, 8, 7, iron)
    c.ell(37, 22, 11, 11, skin)
    c.poly([(28, 16), (22, 0), (33, 12)], rgb('#e8e0cc')); c.poly([(46, 16), (52, 0), (41, 12)], rgb('#e8e0cc'))
    eye(c, 33, 22, '#ffd24a', 2); eye(c, 42, 22, '#ffd24a', 2); c.rect(32, 28, 43, 30, rgb('#1a1010'))
    c.line([(64, 70), (64, 6)], rgb('#6a4a2a'), 3); c.poly([(64, 0), (74, 10), (64, 22), (56, 10)], rgb('#ff7a2a'))
    c.rect(4, 36, 18, 58, iron, 4, outline=rgb('#ff7a2a'), ow=1)
    c.outline(); return c.done()

def volcano_keeper():
    c = Canvas(N, N)
    rock = rgb('#2e2a30'); lava = rgb('#ff6a1a')
    c.poly([(10, 70), (16, 30), (28, 20), (50, 20), (62, 30), (70, 70)], rock)
    for (x0, y0, x1, y1) in [(24, 30, 30, 50), (46, 28, 40, 48), (20, 56, 34, 66), (50, 54, 62, 64), (36, 24, 38, 44)]:
        c.line([(x0, y0), (x1, y1)], lava, 2.4)
    c.glow(38, 40, 12, rgb('#ff7a2a', 120)); c.ell(38, 42, 6, 6, rgb('#ffd24a'))
    c.ell(38, 14, 11, 10, shade(rock, 0.1))
    c.poly([(28, 8), (32, -2), (36, 6), (38, -4), (40, 6), (44, -2), (48, 8)], rgb('#ff8a2a'))
    eye(c, 33, 14, '#ffd24a', 2); eye(c, 43, 14, '#ffd24a', 2)
    c.rect(2, 36, 14, 66, shade(rock, -0.1), 5); c.rect(62, 36, 76, 66, shade(rock, -0.1), 5)
    c.outline(); return c.done()

def ash_lord():
    c = Canvas(N, N)
    robe = rgb('#26202c'); ember = rgb('#ff6a1a')
    c.poly([(22, 28), (56, 28), (70, 70), (8, 70)], robe)
    c.poly([(30, 34), (48, 34), (54, 70), (24, 70)], shade(robe, 0.15))
    for i in range(5): c.line([(18 + i * 11, 66), (22 + i * 11, 58)], ember, 1.6)
    c.ell(39, 22, 10, 10, rgb('#cfc6b8'))
    c.rect(30, 20, 48, 26, rgb('#140f18')); eye(c, 35, 23, '#ff8a2a', 2); eye(c, 43, 23, '#ff8a2a', 2)
    c.poly([(26, 14), (30, 0), (34, 10), (39, -4), (44, 10), (48, 0), (52, 14)], rgb('#ff8a2a'))
    c.glow(39, 6, 12, rgb('#ff6a1a', 100))
    c.line([(64, 72), (64, 4)], rgb('#4a3a30'), 3)
    c.glow(64, 4, 9, rgb('#ff6a1a', 120)); c.ell(64, 6, 6, 6, rgb('#ff8a2a')); c.ell(64, 6, 3, 3, rgb('#ffd24a'))
    c.ell(14, 40, 6, 6, rgb('#cfc6b8')); c.line([(14, 40), (24, 34)], robe, 4)
    c.outline(); return c.done()

MOBS = {1: lambda: wolf(False), 2: rat, 3: skeleton_archer, 4: goblin, 5: lambda: troll(False), 6: lambda: wolf(True), 7: ogre, 8: elemental,
        9: dark_mage, 10: giant, 11: yeti, 12: bone_knight, 13: serpent, 14: executioner, 15: ice_guardian, 16: royal_guard,
        17: hellhound, 18: lava_golem, 19: fire_elemental, 20: demon_guard, 21: volcano_keeper, 22: ash_lord}

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'out'
    ims = []
    os.makedirs(out, exist_ok=True)
    for k, f in MOBS.items():
        im = f(); im.save(f'{out}/m_{k}.png'); ims.append(im)
    sheet(ims, 11).save('/tmp/shots/units_mobs.png')
