"""Значки для круглых кнопок (сумка, стоп) — из бокового меню макета + нарисованный знак «стоп».
Запуск: python3 hud_art2.py <лист 2576x2576> <папка_вывода>"""
import sys, numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGB')
S = 2.576
ox, oy = int(920 * S), int(280 * S)

def key(img, thr=30):
    a = np.asarray(img).astype(np.float32)
    ring = np.concatenate([a[:3].reshape(-1, 3), a[-3:].reshape(-1, 3), a[:, :3].reshape(-1, 3), a[:, -3:].reshape(-1, 3)])
    bg = np.median(ring, axis=0)
    d = np.linalg.norm(a - bg, axis=-1)
    lab, n = ndi.label(d < thr)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    m = ndi.binary_dilation(np.isin(lab, list(edge)), iterations=1)
    al = Image.fromarray(np.where(m, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    r = Image.fromarray(a.astype(np.uint8)).convert('RGBA'); r.putalpha(al)
    return r

def fit(r, size=96, pad=6):
    bb = r.getchannel('A').point(lambda v: 255 if v > 40 else 0).getbbox()
    r = r.crop(bb)
    k = (size - 2 * pad) / max(r.size)
    r = r.resize((max(1, int(r.size[0] * k)), max(1, int(r.size[1] * k))), Image.LANCZOS)
    c = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    c.alpha_composite(r, ((size - r.size[0]) // 2, (size - r.size[1]) // 2))
    return c

for name, (y0, y1) in {'hud_bag': (10, 160), 'hud_quest': (175, 290), 'hud_swords': (315, 425)}.items():
    c = im.crop((ox + 40, oy + y0, ox + 160, oy + y1))
    fit(key(c)).save(f'{out}/{name}.png')

# знак «стоп»: красный восьмиугольник с белым квадратом
n = 96
big = Image.new('RGBA', (n * 4, n * 4), (0, 0, 0, 0))
d = ImageDraw.Draw(big)
import math
cx = cy = n * 2; R = n * 1.8
pts = [(cx + R * math.cos(math.pi / 8 + i * math.pi / 4), cy + R * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
d.polygon(pts, fill=(120, 20, 22, 255))
R2 = R * 0.9
pts2 = [(cx + R2 * math.cos(math.pi / 8 + i * math.pi / 4), cy + R2 * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
d.polygon(pts2, fill=(205, 48, 44, 255))
R3 = R * 0.74
pts3 = [(cx + R3 * math.cos(math.pi / 8 + i * math.pi / 4), cy + R3 * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
d.line(pts3 + [pts3[0]], fill=(255, 150, 130, 255), width=6)
q = n * 0.62
d.rounded_rectangle((cx - q, cy - q, cx + q, cy + q), radius=18, fill=(250, 238, 225, 255))
big.resize((n, n), Image.LANCZOS).save(f'{out}/hud_stop.png')
