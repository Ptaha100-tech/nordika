"""Спрайты существ: игроки (5 рас × 2 класса), жители и 16 видов монстров. Смотрят вправо, ноги внизу по центру."""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from common import *

SKIN = {0: '#e8b894', 1: '#f1cfae', 2: '#8d93b8', 3: '#7fae5a', 4: '#d9a27e'}
HAIR = {0: '#5a3a22', 1: '#e8d98a', 2: '#e8ecf5', 3: '#1f1b1a', 4: '#a4521f'}
W = 64

def person(race, cls, kind=None):
    """kind: None — игрок; 'merchant' | 'elder' | 'guide' | 'master' — жители"""
    c = Canvas(W, W)
    skin = rgb(SKIN[race]); hair = rgb(HAIR[race])
    short = race == 4
    big = race == 3
    top = 14 if not short else 22          # верх головы
    # --- плащ / халат сзади
    if kind == 'guide':
        c.poly([(18, 26), (46, 26), (50, 54), (14, 54)], rgb('#2c7f8c'))
    if kind == 'master' or (kind is None and cls == 0):
        c.poly([(20, 26), (44, 26), (48, 52), (16, 52)], rgb('#8c2d2d' if kind == 'master' else '#44506b'))
    # --- ноги
    legc = rgb('#4a3d33') if not (cls == 1 and kind is None) else rgb('#3b2f55')
    c.rect(23, 46, 30, 58, legc, 2); c.rect(34, 46, 41, 58, legc, 2)
    c.rect(22, 55, 31, 60, rgb('#2a211c'), 2); c.rect(33, 55, 42, 60, rgb('#2a211c'), 2)
    # --- тело
    bw = 15 if big else 13
    if kind == 'merchant':
        body = rgb('#6b8a4e')
    elif kind == 'elder':
        body = rgb('#8a8f99')
    elif kind == 'guide':
        body = rgb('#3a99a8')
    elif kind == 'master':
        body = rgb('#b24444')
    else:
        body = rgb('#7d8aa6') if cls == 0 else rgb('#6a4fb0')
    robe = (cls == 1 and kind is None) or kind in ('elder',)
    if robe:
        c.poly([(32 - bw, 28), (32 + bw, 28), (32 + bw + 4, 56), (32 - bw - 4, 56)], body)
        c.poly([(32 - 3, 28), (32 + 3, 28), (32 + 5, 56), (32 - 5, 56)], shade(body, 0.35))
        c.rect(32 - bw, 40, 32 + bw, 43, shade(body, -0.35))   # пояс
    else:
        c.rect(32 - bw, 27, 32 + bw, 48, body, 4)
        if kind is None and cls == 0 or kind == 'master':
            c.rect(32 - bw + 2, 29, 32 + bw - 2, 40, shade(rgb('#b9c3d4'), -0.05), 3)       # нагрудник
            c.ell(32 - bw, 29, 5, 4, rgb('#cfd7e6')); c.ell(32 + bw, 29, 5, 4, rgb('#cfd7e6'))  # наплечники
            c.rect(32 - bw, 42, 32 + bw, 45, rgb('#6a4a2a'))
        if kind == 'merchant':
            c.rect(32 - bw + 1, 34, 32 + bw - 1, 50, rgb('#e8dcb8'), 3)                     # фартук
            c.rect(32 - bw - 5, 30, 32 - bw + 1, 46, rgb('#7a5a34'), 2)                      # рюкзак
        if kind == 'guide':
            c.poly([(32 - 9, 26), (32 + 9, 26), (32, 38)], rgb('#1f5d68'))
    # --- руки
    arm = rgb('#6a7590') if kind is None and cls == 0 else shade(body, -0.15)
    c.ell(32 - bw - 1, 36, 4, 7, arm)
    c.ell(32 + bw + 1, 36, 4, 7, arm)
    c.ell(32 + bw + 2, 43, 3.2, 3.2, skin)
    # --- голова
    hr = 10 if not big else 11
    hy = top + hr
    if race == 3: c.ell(32, hy, hr + 1, hr, skin)
    else: c.ell(32, hy, hr, hr, skin)
    # уши
    if race in (1, 2):
        c.poly([(32 - hr + 1, hy - 3), (32 - hr - 8, hy - 9), (32 - hr + 1, hy + 2)], skin)
        c.poly([(32 + hr - 1, hy - 3), (32 + hr + 8, hy - 9), (32 + hr - 1, hy + 2)], skin)
    # волосы
    if race == 0: c.ell(32, hy - 5, hr, hr - 4, hair)
    elif race in (1, 2): c.ell(32, hy - 5, hr + 1, hr - 3, hair); c.rect(32 - hr - 1, hy - 4, 32 - hr + 3, hy + 10, hair, 2)
    elif race == 3: c.poly([(32 - 6, hy - 11), (32, hy - 17), (32 + 6, hy - 11)], hair)
    # глаза (смотрят вправо)
    ey = hy + 1
    c.ell(32 + 3, ey, 1.8, 2.4, rgb('#1b1b24')); c.ell(32 + 9, ey, 1.8, 2.4, rgb('#1b1b24'))
    if race == 2: c.ell(32 + 3, ey, 1.4, 2, rgb('#c84adf')); c.ell(32 + 9, ey, 1.4, 2, rgb('#c84adf'))
    if race == 3:
        c.poly([(32 + 2, hy + 7), (32 + 4, hy + 2), (32 + 5, hy + 7)], rgb('#f4f0dc'))
        c.poly([(32 + 8, hy + 7), (32 + 9, hy + 2), (32 + 11, hy + 7)], rgb('#f4f0dc'))
    if race == 4 or kind == 'elder':
        bc = rgb('#a4521f') if race == 4 and kind != 'elder' else rgb('#f2f2f2')
        c.poly([(32 - 8, hy + 3), (32 + 8, hy + 3), (32 + 5, hy + 16), (32, hy + 20), (32 - 5, hy + 16)], bc)
    # головные уборы
    if kind == 'merchant':
        c.ell(32, hy - 6, hr + 5, 3.5, rgb('#7a5a34')); c.ell(32, hy - 8, hr - 2, 6, rgb('#8c6a3e'))
    elif kind == 'guide':
        c.poly([(32 - hr - 2, hy + 4), (32, hy - hr - 4), (32 + hr + 2, hy + 4), (32 + hr - 2, hy + 8), (32 - hr + 2, hy + 8)], rgb('#2c7f8c'))
        c.ell(32 + 3, hy + 1, 7, 7, skin)
        c.ell(32 + 3, ey, 1.8, 2.4, rgb('#1b1b24')); c.ell(32 + 9, ey, 1.8, 2.4, rgb('#1b1b24'))
    elif kind == 'master' or (kind is None and cls == 0 and race in (3, 4)):
        c.poly([(32 - hr, hy - 1), (32 - hr + 2, hy - hr - 1), (32 + hr - 2, hy - hr - 1), (32 + hr, hy - 1), (32 + hr - 2, hy - 4), (32 - hr + 2, hy - 4)], rgb('#cfd7e6'))
        if kind == 'master' or race == 3:
            c.poly([(32 - hr + 1, hy - hr), (32 - hr - 5, hy - hr - 6), (32 - hr + 4, hy - hr + 3)], rgb('#e8e2c8'))
            c.poly([(32 + hr - 1, hy - hr), (32 + hr + 5, hy - hr - 6), (32 + hr - 4, hy - hr + 3)], rgb('#e8e2c8'))
    elif kind is None and cls == 1:
        c.poly([(32 - hr - 3, hy - 3), (32 + hr + 3, hy - 3), (32 + 4, hy - 4), (32 + 12, hy - 22), (32 - 4, hy - 8)], rgb('#4a3a8c'))
        c.ell(32, hy - 4, hr + 3, 3, rgb('#4a3a8c'))
        c.ell(32 + 12, hy - 22, 2, 2, rgb('#e6d36a'))
    # --- оружие
    hx, hy2 = 32 + bw + 2, 43
    if kind is None and cls == 0:
        c.line([(hx, hy2 + 2), (hx + 12, hy2 - 22)], rgb('#e9edf5'), 3.2)
        c.line([(hx + 12, hy2 - 22), (hx + 14, hy2 - 28)], rgb('#ffffff'), 2.2)
        c.line([(hx - 4, hy2 - 3), (hx + 5, hy2 - 6)], rgb('#6a4a2a'), 2.6)
    elif kind is None and cls == 1:
        c.line([(hx, hy2 + 14), (hx + 1, hy2 - 28)], rgb('#7a5632'), 2.6)
        c.glow(hx + 1, hy2 - 31, 6, (120, 220, 255, 150))
        c.ell(hx + 1, hy2 - 31, 3.6, 3.6, rgb('#bdf0ff'))
    elif kind == 'master':
        c.line([(hx, hy2 + 4), (hx + 3, hy2 - 24)], rgb('#cfd7e6'), 3.6)
        c.line([(hx - 4, hy2 - 2), (hx + 6, hy2 - 4)], rgb('#6a4a2a'), 3)
    elif kind == 'elder':
        c.line([(hx, hy2 + 14), (hx + 1, hy2 - 24)], rgb('#6a4a2a'), 2.6)
        c.ell(hx + 1, hy2 - 26, 3.2, 3.2, rgb('#d8a74a'))
    elif kind == 'guide':
        c.line([(hx + 2, hy2 - 8), (hx + 2, hy2 - 2)], rgb('#6a4a2a'), 1.4)
        c.glow(hx + 2, hy2 + 2, 6, (255, 200, 90, 180)); c.rect(hx - 1, hy2 - 2, hx + 5, hy2 + 5, rgb('#ffd987'), 1.5)
    elif kind == 'merchant':
        c.rect(hx - 2, hy2 - 2, hx + 7, hy2 + 7, rgb('#d8a74a'), 2, outline=rgb('#6a4a2a'), ow=0.8)
    c.outline()
    return c.done()

def save(im, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'out'
    ims = []
    for r in range(5):
        for k in range(2):
            im = person(r, k); save(im, f'{out}/c_{r}_{k}.png'); ims.append(im)
    for kd in ('merchant', 'elder', 'guide', 'master'):
        im = person(0, 0, kd); save(im, f'{out}/n_{kd}.png'); ims.append(im)
    sheet(ims, 7).save('/tmp/shots/units_people.png')
