"""Вырезает элементы интерфейса из листа (рамка героя, джойстик, золотые кнопки) в client/art/hud.
Запуск: python3 hud_art.py <лист 2576x2576> <папка_вывода>"""
import sys, os, json
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
im = Image.open(src).convert('RGB')
A = np.asarray(im).astype(np.float32)
S = 2.576
def o(v): return int(round(v * S))

def key_bg(img, thr=22):
    """Прозрачным делаем только тёмный фон, связанный с краем картинки."""
    a = np.asarray(img.convert('RGB')).astype(np.float32)
    h, w, _ = a.shape
    ring = np.concatenate([a[:4].reshape(-1, 3), a[-4:].reshape(-1, 3), a[:, :4].reshape(-1, 3), a[:, -4:].reshape(-1, 3)])
    bg = np.median(ring, axis=0)
    d = np.linalg.norm(a - bg, axis=-1)
    cand = d < thr
    lab, n = ndi.label(cand)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    m = np.isin(lab, list(edge))
    m = ndi.binary_dilation(m, iterations=1)
    alpha = np.where(m, 0, 255).astype(np.uint8)
    alpha = np.asarray(Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(0.8)))
    rgba = np.dstack([a.astype(np.uint8), alpha])
    return Image.fromarray(rgba, 'RGBA')

def circle_cut(cx, cy, r, inner=0, keep_bg=False):
    box = (o(cx - r), o(cy - r), o(cx + r), o(cy + r))
    c = im.crop(box).convert('RGBA')
    w, hh = c.size
    yy, xx = np.mgrid[0:hh, 0:w]
    d = np.hypot(xx - w / 2, yy - hh / 2)
    al = np.clip((min(w, hh) / 2 - 1 - d) * 2, 0, 1) * 255
    if inner:
        ri = inner * S
        al = al * np.clip((d - ri) * 0.6, 0, 1)
    c.putalpha(Image.fromarray(al.astype(np.uint8)))
    return c

# ---------- рамка героя ----------
X0, Y0, X1, Y1 = 26, 26, 1860, 650
panel = im.crop((X0, Y0, X1, Y1)).copy()
P = np.asarray(panel).astype(np.float32)
def pc(x, y): return (o(x) - X0, o(y) - Y0)   # координаты листа (как на сетке 1000) -> панель

# координаты в «верхней вырезке» (как смотрел глазами): начало = (170,30) на сетке 1000
tx0, ty0 = o(170), o(30)
def tp(x, y): return (tx0 + x - X0, ty0 + y - Y0)

def fill_rows(x_from, x_to, y_from, y_to, sample_x, rows_src=None):
    """Закрасить прямоугольник цветом столбца sample_x по строкам."""
    for y in range(y_from, y_to):
        sy = y if rows_src is None else rows_src(y)
        col = P[sy, sample_x - 3:sample_x + 3].mean(axis=0)
        P[y, x_from:x_to] = col

# надпись уровня и имени — закрашиваем фоном плашки
lx, ly = tp(165, 48)
fill_rows(lx - 4, lx + 185, ly, ly + 70, lx - 16)
nx, ny = tp(500, 38)
fill_rows(nx, nx + 440, ny, ny + 74, nx - 24)

# жёлоб для полос: рисуем сами тёмной заливкой с градиентом
def trough_poly(x0, y0, x1, y1):
    xm = (y0 + y1) / 2
    ch = (y1 - y0) * 0.22
    return [(x0 + ch, y0), (x1 - ch, y0), (x1, xm), (x1 - ch, y1), (x0 + ch, y1), (x0, xm)]
HP = (190, 180, 1128, 270)
MP = (190, 324, 1128, 412)
mp_tx = tp(1030, 0)[0]
tr_rows = P[tp(0, 330)[1]:tp(0, 408)[1], mp_tx - 4:mp_tx + 4].mean(axis=1)   # цвет жёлоба по высоте
def paint_trough(box):
    x0, y0, x1, y1 = box
    (px0, py0), (px1, py1) = tp(x0, y0), tp(x1, y1)
    img = Image.fromarray(P.astype(np.uint8))
    d = ImageDraw.Draw(img)
    poly = trough_poly(px0, py0, px1, py1)
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    m = np.asarray(mask) > 0
    for y in range(py0, py1 + 1):
        t = (y - py0) / max(1, py1 - py0)
        ri = int(t * (len(tr_rows) - 1))
        col = tr_rows[min(len(tr_rows) - 1, max(0, ri))]
        row = m[y]
        P[y, row] = col
    return (px0, py0, px1, py1)
hp_box = paint_trough(HP)
mp_box = paint_trough(MP)
# остатки цветной обводки по краю жёлоба — гасим в серо-чёрный
def desat(box):
    x0, y0, x1, y1 = box
    m = Image.new('L', (P.shape[1], P.shape[0]), 0)
    ImageDraw.Draw(m).polygon(trough_poly(x0 - 12, y0 - 10, x1 + 12, y1 + 10), fill=255)
    inner = Image.new('L', m.size, 0)
    ImageDraw.Draw(inner).polygon(trough_poly(x0 + 2, y0 + 2, x1 - 2, y1 - 2), fill=255)
    ring = (np.asarray(m) > 0) & ~(np.asarray(inner) > 0)
    g = P[..., :3].mean(axis=2) * 0.85
    for ch in range(3):
        P[..., ch] = np.where(ring, g, P[..., ch])
desat(hp_box); desat(mp_box)

# заливки (красная и синяя) собираем из столбцов оригинала
def make_fill(box_top, sample_x):
    x0, y0, x1, y1 = box_top
    w = x1 - x0; h = y1 - y0
    sx = o(170) + sample_x
    img = Image.new('RGBA', (w, h))
    arr = np.zeros((h, w, 4), np.uint8)
    poly = trough_poly(0, 0, w - 1, h - 1)
    mask = Image.new('L', (w, h), 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    mk = np.asarray(mask) > 0
    for y in range(h):
        col = A[o(30) + y0 + y, sx - 4:sx + 4].mean(axis=0)
        arr[y, :, :3] = col
        arr[y, :, 3] = 255
    arr[~mk, 3] = 0
    return Image.fromarray(arr, 'RGBA')
make_fill((HP[0], HP[1], HP[2], HP[3]), 700).save(f'{out}/fill_hp.png')
make_fill((MP[0], MP[1], MP[2], MP[3]), 560).save(f'{out}/fill_mp.png')

# окно портрета: центр кольца
pcx, pcy = o(128) - X0, o(138) - Y0
pr_in = int(76 * S)
panel = Image.fromarray(P.astype(np.uint8)).convert('RGBA')
panel = key_bg(panel.convert('RGB'))
al = np.asarray(panel).copy()
yy, xx = np.mgrid[0:al.shape[0], 0:al.shape[1]]
dd = np.hypot(xx - pcx, yy - pcy)
al[..., 3] = np.where(dd < pr_in, 0, al[..., 3])
al[480:, :70, 3] = 0   # обрезок чужого орнамента слева внизу
Image.fromarray(al, 'RGBA').save(f'{out}/hero_panel.png')
meta = {
  'panel': [panel.size[0], panel.size[1]],
  'portrait': [pcx, pcy, pr_in],
  'hp': [hp_box[0], hp_box[1], hp_box[2] - hp_box[0], hp_box[3] - hp_box[1]],
  'mp': [mp_box[0], mp_box[1], mp_box[2] - mp_box[0], mp_box[3] - mp_box[1]],
  'lv': [tp(165, 48)[0], tp(165, 48)[1], 190, 70],
  'name': [tp(500, 38)[0], tp(500, 38)[1], 440, 74],
}

# ---------- джойстик ----------
jc = (190, 720); jr = 136
base = circle_cut(*jc, jr)
bp = np.asarray(base).copy()
cx = cy = bp.shape[0] / 2
yy, xx = np.mgrid[0:bp.shape[0], 0:bp.shape[1]]
dd = np.hypot(xx - cx, yy - cy)
ri = 70 * S
# внутренняя «плита» под ручкой — тёмная, чтобы под уехавшей ручкой не было дубля
ring_col = bp[int(cy), int(cx - ri - 10)][:3].astype(np.float32)
disc = np.clip((ri - dd) / 3, 0, 1)
shade = np.clip(1.0 - dd / ri * 0.35, 0.6, 1)[..., None]
for ch in range(3):
    bp[..., ch] = (bp[..., ch] * (1 - disc) + ring_col[ch] * 0.75 * shade[..., 0] * disc).astype(np.uint8)
Image.fromarray(bp, 'RGBA').save(f'{out}/joy_base.png')
knob = circle_cut(jc[0], jc[1], 62)
knob.save(f'{out}/joy_knob.png')

# ---------- круглые золотые кнопки умений ----------
ring = circle_cut(704, 709, 52, inner=39)
ring.save(f'{out}/skill_ring.png')
# кнопка атаки целиком (меч нарисован)
circle_cut(860, 792, 100).save(f'{out}/attack.png')
json.dump(meta, open(f'{out}/hud_meta.json', 'w'))
print(meta)
