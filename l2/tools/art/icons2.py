"""Значки из листов нейросети в рамках: python3 icons2.py <папка с листами> <client/art/icons>
Умения, баффы, украшения, свитки: каждая рамка режется целиком и приводится к 96×96 со скруглением."""
import sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import import_ai as I

def cells(path, thr=26, min_area=1500):
    img = I.load(path); a, bg, dist, objs = I.cut(img, thr=thr, min_area=min_area)
    def inside(x, y):
        sx, sy = x[0][1], x[0][0]; return sy.start >= y[0][0].start and sy.stop <= y[0][0].stop and sx.start >= y[0][1].start and sx.stop <= y[0][1].stop and x is not y
    objs = [o for o in objs if not any(inside(o, q) for q in objs)]
    out = []
    for r in I.rows(objs, tol=0.5):
        boxes = [(sl[1].start, sl[0].start, sl[1].stop, sl[0].stop) for (cy, hh, sl, comp) in r]
        med = sorted(b[2] - b[0] for b in boxes)[len(boxes) // 2]
        row = []
        for b in boxes:
            w = b[2] - b[0]
            if w > 1.7 * med:                      # две рамки слиплись: делим пополам
                m = (b[0] + b[2]) // 2; row += [(b[0], b[1], m, b[3]), (m, b[1], b[2], b[3])]
            else: row.append(b)
        out.append(sorted(row))
    return img, out

def icon(img, b, inset=0.05, size=96):
    w, h = b[2] - b[0], b[3] - b[1]; ix, iy = int(w * inset), int(h * inset)
    sub = img.crop((b[0] + ix, b[1] + iy, b[2] - ix, b[3] - iy)).convert('RGBA').resize((size, size), Image.LANCZOS)
    return I.rounded(sub, size // 7)

def run(src, out):
    P = lambda n: os.path.join(src, n); save = lambda im, n: im.save(os.path.join(out, n + '.png'))
    # пассивные умения 50..58: три ряда по три
    img, rs = cells(P('2390dc82-image.png')); assert [len(r) for r in rs] == [3, 3, 3], rs
    for i, b in enumerate([b for r in rs for b in r]): save(icon(img, b), 's_%d' % (50 + i))
    # благословение, воскрешение, свитки воскрешения
    img, rs = cells(P('48e93fa7-image.png')); assert [len(r) for r in rs] == [2, 2]
    save(icon(img, rs[0][0]), 's_40'); save(icon(img, rs[0][1]), 's_41'); save(icon(img, rs[1][0]), 'i_t240'); save(icon(img, rs[1][1]), 'i_t241')
    # баффы: 24 значка в 4 рядах по 6 и три больших
    img, rs = cells(P('efcbdca4-image.jpg')); assert [len(r) for r in rs] == [6, 6, 6, 6, 3], [len(r) for r in rs]
    g = lambda r, c: rs[r - 1][c - 1]
    BUFF = {1: (1, 2), 2: (3, 2), 3: (3, 5), 4: 'spark', 5: (1, 5), 6: (4, 5), 7: (1, 1), 8: (5, 1), 9: (2, 1), 10: (3, 3), 11: (3, 1), 12: (1, 6),
            13: (4, 3), 14: (5, 3), 15: (4, 6), 16: (4, 1), 17: (1, 4), 18: (2, 2), 19: (5, 2), 20: (2, 4), 21: (2, 3), 22: (2, 5), 23: (2, 6), 24: (3, 6)}
    for k, v in BUFF.items():
        if v == 'spark': im = I.hue_shift(icon(img, g(2, 1)), 150, 1.0, 1.0)
        else: im = icon(img, g(*v))
        save(im, 'b_%d' % k)
    # украшения: ряды 1–2 обычные (медь, серебро, золото, платина), ряды 3–7 — добыча с боссов
    img, rs = cells(P('e5ea066a-image.png')); assert [len(r) for r in rs] == [6, 6, 7, 7, 7, 7, 8], [len(r) for r in rs]
    g = lambda r, c: rs[r - 1][c - 1]
    for i, n in enumerate([300, 301, 302, 303, 304, 305]): save(icon(img, g(1, i + 1)), 'i_j%d' % n)
    for i, n in enumerate([306, 307, 308, 309, 310, 311]): save(icon(img, g(2, i + 1)), 'i_j%d' % n)
    JW = {320: (3, 2), 321: (4, 3), 322: (6, 2), 323: (3, 5), 324: (4, 6), 325: (7, 2), 326: (3, 6), 327: (4, 1), 328: (6, 3),
          329: (3, 4), 330: (4, 4), 331: (6, 4), 332: (3, 7), 333: (5, 4), 334: (6, 5), 335: (3, 1), 336: (4, 2), 337: (6, 1)}
    for k, v in JW.items(): save(icon(img, g(*v)), 'i_j%d' % k)

if __name__ == '__main__': run(sys.argv[1], sys.argv[2])
