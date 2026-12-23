"""Иконки вещей (48x48) и умений (48x48)."""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from common import *

out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/arti'
os.makedirs(out, exist_ok=True)
GRADE_COL = {0: '8a929c', 1: '5fb36a', 2: '5a8fe0', 3: 'b070e6', 4: 'e0a030'}
METAL = {0: '9a9fa6', 1: 'b9c0c8', 2: 'd2dae6', 3: 'a9e6f4', 4: 'ffb070'}
CLOTH = {0: '8a6a46', 1: '7d8a96', 2: '5f78a8', 3: '7fb2d8', 4: 'd88a4a'}

def frame(c, col, bg='1b2233'):
    c.rect(1, 1, 47, 47, rgb(bg), r=7, outline=rgb(col), ow=2)
    c.rect(4, 4, 44, 14, (255, 255, 255, 14), r=4)

def sword(g):
    c = Canvas(48, 48); frame(c, GRADE_COL[g])
    m = rgb(METAL[g])
    c.poly([(30, 8), (35, 13), (17, 32), (12, 27)], m, outline=shade(m, -.5))
    c.poly([(30, 8), (35, 13), (33, 15), (28, 10)], shade(m, .35))
    c.line([(11, 26), (22, 37)], rgb('c9a05a'), 4)
    c.line([(14, 31), (9, 40)], rgb('6a4a2a'), 4)
    c.ell(8, 41, 2.5, 2.5, rgb('c9a05a'))
    if g >= 2: c.glow(24, 22, 14, (120, 200, 255, 60 + 25 * g))
    return c.done()

def staff(g):
    c = Canvas(48, 48); frame(c, GRADE_COL[g])
    c.line([(14, 42), (31, 14)], rgb('7a5a3a'), 4)
    gem = [rgb('7fd6c8'), rgb('7fd6c8'), rgb('6fb0ff'), rgb('d29bff'), rgb('ff9a3a')][g]
    c.glow(33, 11, 10, gem[:3] + (110,))
    c.poly([(33, 4), (39, 11), (33, 18), (27, 11)], gem, outline=shade(gem, -.5))
    c.poly([(33, 4), (39, 11), (33, 11)], shade(gem, .4))
    return c.done()

def armor(g):
    c = Canvas(48, 48); frame(c, GRADE_COL[g])
    m = rgb(CLOTH[g]) if g == 0 else rgb(METAL[g])
    c.poly([(14, 10), (20, 8), (24, 12), (28, 8), (34, 10), (40, 18), (35, 22), (33, 20), (33, 40), (15, 40), (15, 20), (13, 22), (8, 18)], m, outline=shade(m, -.5))
    c.line([(24, 12), (24, 40)], shade(m, -.3), 1.5)
    c.poly([(15, 28), (33, 28), (33, 31), (15, 31)], shade(m, -.25))
    if g >= 2: c.ell(24, 22, 3, 3, rgb('f0c24a'))
    return c.done()

def helm(g):
    c = Canvas(48, 48); frame(c, GRADE_COL[g])
    m = rgb(CLOTH[g]) if g == 0 else rgb(METAL[g])
    c.ell(24, 26, 15, 15, m, outline=shade(m, -.5), ow=1.5)
    c.rect(9, 26, 39, 40, (0, 0, 0, 0))
    c.rect(11, 25, 37, 31, rgb('171b26'), r=2)
    c.rect(22, 25, 26, 38, shade(m, -.25))
    if g >= 2:
        c.poly([(24, 4), (28, 14), (20, 14)], rgb('d94a4a'))
    return c.done()

def boots(g):
    c = Canvas(48, 48); frame(c, GRADE_COL[g])
    m = rgb(CLOTH[g]) if g == 0 else rgb(METAL[g])
    c.poly([(14, 8), (26, 8), (26, 28), (40, 34), (40, 40), (12, 40), (12, 30)], m, outline=shade(m, -.5))
    c.rect(12, 38, 40, 42, shade(m, -.45))
    c.line([(14, 14), (26, 14)], shade(m, -.3), 1.5)
    return c.done()

def potion(kind, size):
    c = Canvas(48, 48); frame(c, '8a929c')
    col = rgb('d94a4a') if kind == 'hp' else rgb('4a8be0')
    k = {1: 0.8, 2: 1.0, 3: 1.2}[size]
    cx, cy = 24, 29
    r = 11 * k
    c.rect(cx - 3.5, cy - r - 9, cx + 3.5, cy - r + 1, rgb('c9d4e0'), outline=rgb('5a6270'), ow=1)
    c.rect(cx - 4, cy - r - 12, cx + 4, cy - r - 8, rgb('8a5a3a'), r=1)
    c.ell(cx, cy, r, r, rgb('c9d4e0') + (), outline=rgb('5a6270'), ow=1.5)
    c.ell(cx, cy + 2, r - 2.5, r - 3, col)
    c.ell(cx - r * .4, cy - r * .3, 3, 2, (255, 255, 255, 150))
    if size == 3: c.glow(cx, cy, r + 4, col[:3] + (80,))
    return c.done()

def scroll(kind):
    """Свиток усиления: оружие - красная печать и меч, броня - синяя печать и щит."""
    c = Canvas(48, 48); frame(c, 'c9a24a')
    c.rect(9, 13, 39, 35, rgb('efe2bf'), outline=rgb('8a6a3a'), ow=1.5, r=2)
    c.rect(6, 10, 12, 38, rgb('d8c08a'), outline=rgb('8a6a3a'), ow=1.5, r=3)
    c.rect(36, 10, 42, 38, rgb('d8c08a'), outline=rgb('8a6a3a'), ow=1.5, r=3)
    col = rgb('c0392b') if kind == 'w' else rgb('2f6fb5')
    if kind == 'w':
        c.line([(18, 30), (30, 18)], rgb('5a6270'), 3); c.line([(16, 20), (22, 26)], rgb('8a5a3a'), 2.5)
    else:
        c.poly([(18, 17), (30, 17), (30, 26), (24, 32), (18, 26)], rgb('5a6270'), outline=rgb('2a2f38'))
    c.ell(33, 33, 5, 5, col, outline=shade(col, -.5), ow=1.2)
    c.glow(24, 24, 18, col[:3] + (50,))
    return c.done()

def trophy(i):
    c = Canvas(48, 48); frame(c, '8a929c')
    t = i - 200
    if t == 0:    # шкура
        c.poly([(10, 14), (36, 10), (40, 30), (30, 40), (14, 38), (8, 26)], rgb('8a8a92'), outline=rgb('4a4a52'))
        c.line([(16, 18), (30, 22)], rgb('6a6a72'), 1.5); c.line([(14, 28), (28, 32)], rgb('6a6a72'), 1.5)
    elif t == 1:  # хвост
        c.line([(12, 36), (20, 22), (30, 20), (38, 10)], rgb('c98f8f'), 4)
        c.ell(12, 36, 4, 4, rgb('b87878'))
    elif t == 2:  # кость
        c.line([(12, 36), (36, 12)], rgb('e8e0cc'), 5)
        for p in [(10, 34), (14, 38), (34, 10), (38, 14)]: c.ell(p[0], p[1], 4, 4, rgb('e8e0cc'))
    elif t == 3:  # осколок
        c.poly([(14, 38), (10, 20), (24, 8), (36, 18), (34, 38)], rgb('7a8088'), outline=rgb('43474e'))
        c.poly([(24, 8), (36, 18), (24, 22)], rgb('9aa2ac'))
    elif t in (4, 5, 6):  # клыки и рог
        col = {4: 'e6dcc0', 5: 'bfe6f6', 6: 'c9b08a'}[t]
        c.poly([(14, 38), (22, 8), (34, 38)], rgb(col), outline=shade(rgb(col), -.5))
        c.poly([(22, 8), (26, 30), (22, 30)], shade(rgb(col), .3))
    elif t == 7:  # искра
        c.glow(24, 24, 16, (255, 220, 90, 120))
        c.poly([(26, 6), (14, 26), (23, 26), (19, 42), (34, 20), (25, 20)], rgb('ffd24a'), outline=rgb('b8860b'))
    elif t == 8:  # тёмный кристалл
        c.glow(24, 24, 16, (150, 70, 220, 110))
        c.poly([(24, 5), (36, 18), (30, 42), (18, 42), (12, 18)], rgb('7a3fc0'), outline=rgb('3a1a6a'))
        c.poly([(24, 5), (36, 18), (24, 22)], rgb('b57be8'))
    elif t == 9:  # сердце великана
        c.glow(24, 26, 16, (220, 60, 60, 100))
        c.ell(18, 21, 9, 9, rgb('c43a3a')); c.ell(30, 21, 9, 9, rgb('c43a3a'))
        c.poly([(9, 24), (39, 24), (24, 42)], rgb('c43a3a'))
        c.ell(16, 18, 3, 2, (255, 255, 255, 120))
    elif t == 10:  # шерсть
        for i2 in range(6): c.line([(12 + i2 * 5, 36), (14 + i2 * 5, 12 + (i2 % 2) * 4)], rgb('eef5fb'), 3)
    elif t == 11:  # шлем рыцаря
        c.ell(24, 26, 14, 14, rgb('7a5a44'), outline=rgb('3e2c20'), ow=1.5)
        c.rect(12, 26, 36, 31, rgb('171b26'))
        c.line([(14, 16), (30, 34)], rgb('a8553a'), 2)
    elif t == 12:  # чешуя
        for (x, y) in [(16, 16), (30, 16), (23, 24), (14, 30), (32, 30), (23, 38)]:
            c.poly([(x - 7, y), (x, y - 7), (x + 7, y), (x, y + 8)], rgb('4f9a8a'), outline=rgb('28564a'))
    elif t == 13:  # цепь
        for k in range(5):
            c.ell(12 + k * 6, 14 + k * 5, 5, 3.5, rgb('9a9fa6'), outline=rgb('4a4e56'), ow=1)
    elif t == 14:  # ледяное ядро
        c.glow(24, 24, 18, (120, 210, 255, 130))
        c.ell(24, 24, 11, 11, rgb('9be3ff'), outline=rgb('3e8fb8'), ow=1.5)
        c.ell(20, 20, 4, 3, (255, 255, 255, 190))
    elif t == 16:  # пепельный клык
        c.glow(24, 26, 14, (255, 120, 40, 80))
        c.poly([(14, 38), (22, 8), (34, 38)], rgb('4a3a3a'), outline=rgb('1c1414')); c.poly([(22, 8), (26, 30), (22, 30)], rgb('ff7a2a'))
    elif t == 17:  # осколок лавы
        c.glow(24, 24, 16, (255, 110, 30, 110))
        c.poly([(14, 38), (10, 20), (24, 8), (36, 18), (34, 38)], rgb('3a3438'), outline=rgb('1c181c'))
        c.line([(14, 30), (24, 22), (32, 30)], rgb('ff7a2a'), 2.4)
    elif t == 18:  # язык пламени
        c.glow(24, 26, 16, (255, 110, 30, 120))
        c.poly([(24, 4), (36, 22), (34, 38), (24, 44), (14, 38), (12, 22), (19, 28)], rgb('e8501a')); c.poly([(24, 20), (30, 32), (24, 40), (18, 32)], rgb('ffd24a'))
    elif t == 19:  # рог демона
        c.poly([(12, 40), (14, 22), (26, 6), (38, 10), (28, 16), (24, 40)], rgb('e8e0cc'), outline=rgb('6a5a40'))
        c.poly([(14, 40), (16, 26), (22, 40)], rgb('a82a2a'))
    elif t == 20:  # сердце вулкана
        c.glow(24, 24, 18, (255, 110, 30, 130))
        c.ell(24, 24, 11, 11, rgb('2e2a30'), outline=rgb('1c181c'), ow=1.5)
        c.line([(16, 20), (24, 26), (32, 18)], rgb('ff7a2a'), 2.4); c.ell(24, 24, 4, 4, rgb('ffd24a'))
    elif t == 21:  # корона пепла
        c.glow(24, 26, 16, (255, 120, 40, 100))
        c.poly([(8, 36), (8, 14), (16, 24), (24, 10), (32, 24), (40, 14), (40, 36)], rgb('3a3438'), outline=rgb('1c181c'))
        c.ell(24, 20, 3, 3, rgb('ff7a2a')); c.ell(14, 30, 2.5, 2.5, rgb('ff7a2a')); c.ell(34, 30, 2.5, 2.5, rgb('ff7a2a'))
    else:         # корона
        c.glow(24, 26, 16, (255, 210, 90, 90))
        c.poly([(8, 36), (8, 14), (16, 24), (24, 10), (32, 24), (40, 14), (40, 36)], rgb('e0b85c'), outline=rgb('8a6a1a'))
        c.ell(24, 20, 3, 3, rgb('d94a4a')); c.ell(14, 30, 2.5, 2.5, rgb('4a8be0')); c.ell(34, 30, 2.5, 2.5, rgb('5fb36a'))
    return c.done()

# ---- умения ----
def sk(glyph, col):
    c = Canvas(48, 48)
    base = rgb(col)
    c.rect(1, 1, 47, 47, shade(base, -.75), r=7, outline=shade(base, -.1), ow=2)
    c.glow(24, 24, 20, base[:3] + (70,))
    g = glyph
    L = rgb('f4f6fa')
    if g == 'slash':
        c.poly([(34, 8), (39, 13), (17, 38), (11, 32)], L, outline=shade(base, -.4)); c.line([(10, 33), (18, 41)], rgb('e0b85c'), 3)
    elif g == 'cross':
        c.poly([(24, 8), (30, 8), (30, 18), (40, 18), (40, 30), (30, 30), (30, 40), (24, 40), (24, 30), (14, 30), (14, 18), (24, 18)], L)
    elif g == 'shout':
        for r in (6, 12, 18): c.arc((24 - r, 24 - r, 24 + r, 24 + r), -50, 50, L, 3)
        c.ell(12, 24, 4, 4, L)
    elif g == 'skull':
        c.ell(24, 21, 12, 11, L); c.rect(17, 28, 31, 38, L, r=3)
        c.ell(19, 21, 3.5, 4, shade(base, -.7)); c.ell(29, 21, 3.5, 4, shade(base, -.7))
    elif g == 'whirl':
        for a in range(0, 360, 90): c.arc((8, 8, 40, 40), a, a + 60, L, 4)
        c.line([(24, 24), (36, 12)], L, 3)
    elif g == 'fist':
        c.rect(12, 16, 36, 34, L, r=5); 
        for x in (15, 21, 27, 33): c.ell(x, 15, 3.4, 4, L)
        c.rect(14, 34, 34, 40, shade(L, -.15), r=2)
    elif g == 'shield':
        c.poly([(24, 6), (38, 11), (36, 28), (24, 42), (12, 28), (10, 11)], L, outline=shade(base, -.4))
        c.line([(24, 11), (24, 36)], shade(base, -.2), 2.5); c.line([(15, 20), (33, 20)], shade(base, -.2), 2.5)
    elif g == 'bolt':
        c.poly([(28, 5), (13, 26), (23, 26), (18, 43), (36, 20), (26, 20)], L)
    elif g == 'chain':
        c.poly([(24, 5), (12, 22), (21, 22), (16, 38), (30, 20), (22, 20)], L)
        c.poly([(36, 12), (30, 24), (36, 24), (33, 36), (42, 22), (37, 22)], shade(L, -.15))
    elif g == 'fire':
        c.poly([(24, 5), (35, 20), (34, 33), (24, 42), (14, 33), (13, 20), (19, 25)], L)
        c.poly([(24, 20), (30, 30), (24, 38), (18, 30)], shade(base, .3))
    elif g == 'ice':
        for a in range(0, 180, 60):
            r = math.radians(a)
            c.line([(24 - 16 * math.cos(r), 24 - 16 * math.sin(r)), (24 + 16 * math.cos(r), 24 + 16 * math.sin(r))], L, 3)
        c.ell(24, 24, 4, 4, L)
    elif g == 'arrow':
        c.line([(10, 38), (34, 14)], L, 4); c.poly([(40, 8), (32, 10), (38, 16)], L); c.poly([(8, 40), (14, 38), (10, 34)], L)
    elif g == 'wind':
        for y in (14, 24, 34): c.arc((8, y - 7, 36, y + 7), 200, 340, L, 3)
        c.arc((26, 24, 40, 38), 180, 360, L, 3)
    elif g == 'star':
        pts = []
        for i in range(10):
            r = 17 if i % 2 == 0 else 7; a = math.radians(-90 + i * 36); pts.append((24 + r * math.cos(a), 24 + r * math.sin(a)))
        c.poly(pts, L)
    elif g == 'meteor':
        c.line([(36, 8), (16, 30)], shade(L, -.1), 6); c.glow(16, 30, 12, (255, 160, 60, 140)); c.ell(16, 32, 9, 9, L)
    elif g == 'ring':
        c.ell(24, 24, 15, 15, (0, 0, 0, 0), outline=L, ow=4); c.ell(24, 24, 6, 6, L)
    elif g == 'ankh':
        c.ell(24, 15, 8, 9, (0, 0, 0, 0), outline=L, ow=4); c.line([(24, 22), (24, 42)], L, 4); c.line([(14, 29), (34, 29)], L, 4)
    elif g == 'heart':
        c.ell(18, 19, 8, 8, L); c.ell(30, 19, 8, 8, L); c.poly([(10, 22), (38, 22), (24, 40)], L)
    elif g == 'axe':
        c.line([(14, 40), (34, 10)], rgb('9a6a3a'), 4); c.poly([(22, 10), (40, 12), (34, 26), (22, 22)], L)
    elif g == 'rage':
        c.poly([(24, 6), (30, 18), (42, 20), (32, 28), (36, 40), (24, 33), (12, 40), (16, 28), (6, 20), (18, 18)], L)
    elif g == 'crown':
        c.poly([(8, 36), (8, 14), (16, 24), (24, 10), (32, 24), (40, 14), (40, 36)], L)
    return c.done()

SK = {
    1: ('slash', 'c0503c'), 2: ('shout', 'd89a3c'), 3: ('skull', '9a3cc0'), 4: ('whirl', 'c0503c'), 5: ('fist', 'd0703c'),
    6: ('slash', 'e07a3c'), 7: ('fist', 'e0503c'), 8: ('crown', 'e0b03c'),
    11: ('wind', '5fb0d8'), 12: ('arrow', '5a9ae0'), 13: ('fire', 'e0603c'), 14: ('cross', '5fc084'), 15: ('bolt', 'e0c03c'), 16: ('ice', '5ac0e0'),
    17: ('bolt', 'c0b03c'), 18: ('ice', '3c9ae0'), 19: ('star', '9a6ae0'),
    21: ('shield', '5a8fe0'), 22: ('shield', '8a9ac0'), 23: ('star', 'e0c85c'),
    24: ('rage', 'd03c3c'), 25: ('axe', 'd0603c'), 26: ('heart', 'b02c3c'),
    27: ('meteor', 'e0703c'), 28: ('chain', 'e0d03c'), 29: ('cross', '5fd090'), 30: ('ring', '5fd0a0'), 31: ('star', 'f0e08c'),
    9: ('slash', 'ff7a2a'), 20: ('meteor', 'ff5a2a'),
    32: ('shield', '4a7ad8'), 33: ('rage', 'e0503c'), 34: ('meteor', 'c03c3c'), 35: ('ankh', 'e0d08c'), 36: ('heart', '5fd090'),
}

if __name__ == '__main__':
    for g in range(5):
        sword(g).save(f'{out}/i_sword{g}.png'); staff(g).save(f'{out}/i_staff{g}.png')
        armor(g).save(f'{out}/i_armor{g}.png'); helm(g).save(f'{out}/i_helm{g}.png'); boots(g).save(f'{out}/i_boots{g}.png')
    for s in (1, 2, 3):
        potion('hp', s).save(f'{out}/i_hp{s}.png'); potion('mp', s).save(f'{out}/i_mp{s}.png')
    for i in range(200, 222): trophy(i).save(f'{out}/i_t{i}.png')
    scroll('w').save(f'{out}/i_t230.png'); scroll('a').save(f'{out}/i_t231.png')
    for sid, (gl, col) in SK.items(): sk(gl, col).save(f'{out}/s_{sid}.png')
    os.makedirs('/tmp/shots', exist_ok=True)
    fs = sorted(os.listdir(out)); ims = [Image.open(f'{out}/{f}').convert('RGBA') for f in fs]
    sheet(ims, 14, scale=2).save('/tmp/shots/icons.png')
    print(len(fs))
