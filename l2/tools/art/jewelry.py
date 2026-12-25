"""Иконки бижутерии (кольцо, серьги, ожерелье) и картинки рейд-боссов из готовых монстров.
Запуск: python3 jewelry.py <папка вывода icons> <папка units с m_*.png>"""
import sys, math, colorsys
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

S = 4; N = 96 * S
def hexc(h): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
METAL = {1: ('#c98a4b', '#7a4a22'), 2: ('#dfe6ee', '#8691a3'), 3: ('#ffd24a', '#a8741a'), 4: ('#f4f7ff', '#8aa0c8')}
GEM = {1: '#59c06a', 2: '#4aa8ff', 3: '#ff5a5a', 4: '#b06bff'}

def grad_circle(d, cx, cy, r, c1, c2):
    for i in range(int(r), 0, -2):
        k = i / r; col = tuple(int(c2[j] * k + c1[j] * (1 - k)) for j in range(3))
        d.ellipse((cx - i, cy - i, cx + i, cy + i), fill=col + (255,))

def gem(im, cx, cy, r, col):
    d = ImageDraw.Draw(im); c = hexc(col)
    d.ellipse((cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6), fill=(30, 30, 40, 255))
    dark = tuple(int(v * 0.45) for v in c); light = tuple(min(255, int(v * 1.35 + 30)) for v in c)
    grad_circle(d, cx - r * 0.2, cy - r * 0.2, r, light, dark)
    d.ellipse((cx - r * 0.55, cy - r * 0.6, cx - r * 0.1, cy - r * 0.2), fill=(255, 255, 255, 190))

def band(d, bbox, w, metal):
    hi, lo = hexc(metal[0]), hexc(metal[1])
    d.ellipse(bbox, outline=lo + (255,), width=w)
    b2 = (bbox[0] + 5, bbox[1] + 5, bbox[2] - 5, bbox[3] - 5)
    d.ellipse(b2, outline=hi + (255,), width=max(6, w - 12))

def ring(g, gemc, rare):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); d = ImageDraw.Draw(im); m = METAL[g]
    band(d, (N * 0.22, N * 0.30, N * 0.78, N * 0.92), int(N * 0.12), m)
    d.polygon([(N * 0.38, N * 0.30), (N * 0.62, N * 0.30), (N * 0.68, N * 0.18), (N * 0.32, N * 0.18)], fill=hexc(m[1]) + (255,))
    gem(im, N * 0.5, N * 0.2, N * 0.11 + (N * 0.02 if rare else 0), gemc)
    return im

def earring(g, gemc, rare):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); d = ImageDraw.Draw(im); m = METAL[g]
    for ox in (-0.2, 0.2):
        cx = N * (0.5 + ox)
        d.arc((cx - N * 0.1, N * 0.08, cx + N * 0.1, N * 0.34), 200, 360 + 70, fill=hexc(m[0]) + (255,), width=int(N * 0.045))
        d.line((cx, N * 0.34, cx, N * 0.46), fill=hexc(m[1]) + (255,), width=int(N * 0.03))
        d.polygon([(cx, N * 0.46), (cx - N * 0.07, N * 0.56), (cx, N * 0.80), (cx + N * 0.07, N * 0.56)], fill=hexc(m[1]) + (255,))
        gem(im, cx, N * 0.58, N * 0.065 + (N * 0.012 if rare else 0), gemc)
    return im

def necklace(g, gemc, rare):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); d = ImageDraw.Draw(im); m = METAL[g]
    pts = [(N * (0.12 + 0.76 * t / 40), N * (0.14 + 0.55 * math.sin(math.pi * t / 40) ** 1.6 * 0.9)) for t in range(41)]
    for i in range(len(pts) - 1):
        d.line((pts[i], pts[i + 1]), fill=hexc(m[1]) + (255,), width=int(N * 0.05))
        d.line((pts[i], pts[i + 1]), fill=hexc(m[0]) + (255,), width=int(N * 0.03))
    for i in range(0, 41, 4): d.ellipse((pts[i][0] - 7, pts[i][1] - 7, pts[i][0] + 7, pts[i][1] + 7), fill=hexc(m[0]) + (255,))
    cx, cy = N * 0.5, pts[20][1]
    d.polygon([(cx, cy - N * 0.02), (cx - N * 0.12, cy + N * 0.13), (cx, cy + N * 0.32), (cx + N * 0.12, cy + N * 0.13)], fill=hexc(m[1]) + (255,))
    gem(im, cx, cy + N * 0.14, N * 0.095 + (N * 0.02 if rare else 0), gemc)
    return im

def finish(im, glow=None):
    out = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    if glow:
        h = Image.new('RGBA', (N, N), (0, 0, 0, 0)); hd = ImageDraw.Draw(h)
        hd.ellipse((N * 0.08, N * 0.08, N * 0.92, N * 0.92), fill=hexc(glow) + (120,))
        out.alpha_composite(h.filter(ImageFilter.GaussianBlur(N * 0.07)))
    out.alpha_composite(im)
    return out.resize((96, 96), Image.LANCZOS)

def icons(outdir):
    # магазинные: 300..311, по возрастанию ранга
    for gi in range(4):
        g = gi + 1
        for k, fn in enumerate((ring, earring, necklace)):
            finish(fn(g, GEM[g], False)).save(f'{outdir}/i_j{300 + gi * 3 + k}.png')
    # редкие: 320..337, камень по боссу, свечение
    spec = [(1, '#59c06a'), (2, '#c04aff'), (2, '#4aa8ff'), (3, '#7fe0ff'), (3, '#ffffff'), (4, '#ff4a2a')]
    for bi, (g, gc) in enumerate(spec):
        for k, fn in enumerate((ring, earring, necklace)):
            finish(fn(g, gc, True), glow=gc).save(f'{outdir}/i_j{320 + bi * 3 + k}.png')

def hue(im, dh, sat=1.0, val=1.0):
    a = np.array(im.convert('RGBA')); h = np.array(Image.fromarray(a[:, :, :3]).convert('HSV')).astype(float)
    h[:, :, 0] = (h[:, :, 0] + dh * 255 / 360) % 255; h[:, :, 1] = np.clip(h[:, :, 1] * sat, 0, 255); h[:, :, 2] = np.clip(h[:, :, 2] * val, 0, 255)
    rgb = np.array(Image.fromarray(h.astype('uint8'), 'HSV').convert('RGB'))
    return Image.fromarray(np.dstack([rgb, a[:, :, 3]]), 'RGBA')

def aura(im, col):
    W = im.size[0]; big = Image.new('RGBA', im.size, (0, 0, 0, 0))
    m = im.split()[3].filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(7))
    g = Image.new('RGBA', im.size, hexc(col) + (0,)); g.putalpha(m.point(lambda v: int(v * 0.8)))
    big.alpha_composite(g); big.alpha_composite(im); return big

def bosses(units):
    # (id босса, исходный монстр, поворот оттенка, насыщенность, яркость, цвет ауры)
    spec = [(23, 1, -20, 0.5, 0.55, '#ffcf6a'), (27, 9, 70, 1.3, 1.0, '#9cff6a'), (24, 7, 190, 1.4, 1.05, '#6ad0ff'),
            (28, 15, 40, 1.4, 1.1, '#bfefff'), (25, 16, 160, 0.9, 1.15, '#ffffff'), (26, 22, 0, 1.0, 0.85, '#ff4a2a')]
    for bid, src, dh, sat, val, ac in spec:
        im = Image.open(f'{units}/m_{src}.png').convert('RGBA')
        aura(hue(im, dh, sat, val), ac).save(f'{units}/m_{bid}.png')

if __name__ == '__main__':
    icons(sys.argv[1]); bosses(sys.argv[2])
    o = Image.new('RGBA', (96 * 10, 96 * 3 + 160), (40, 50, 60, 255))
    for i in range(12): o.alpha_composite(Image.open(f'{sys.argv[1]}/i_j{300 + i}.png'), ((i % 10) * 96, (i // 10) * 96))
    for i in range(18): o.alpha_composite(Image.open(f'{sys.argv[1]}/i_j{320 + i}.png'), (i % 10 * 96, 192 + (i // 10) * 0))
    o.convert('RGB').save('/tmp/shots/jew.png')
