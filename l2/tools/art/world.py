"""Земля (бесшовная), площадь селения и украшения мира."""
import sys, os, math, random
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from common import *

out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/artout'
os.makedirs(out, exist_ok=True)
N = 256

def noise(seed, sigma, n=N):
    r = np.random.RandomState(seed).rand(n, n)
    a = gaussian_filter(r, sigma, mode='wrap')
    a = (a - a.min()) / (a.max() - a.min() + 1e-9)
    return a

def tint(base, dark, light, t):
    b = np.array(base, float); d = np.array(dark, float); l = np.array(light, float)
    t = t[..., None]
    lo = d + (b - d) * np.clip(t * 2, 0, 1)
    hi = b + (l - b) * np.clip(t * 2 - 1, 0, 1)
    return np.where(t < 0.5, lo, hi)

def save_tile(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype('uint8'), 'RGB').save(os.path.join(out, name))

def grass():
    t = 0.5 * noise(1, 18) + 0.3 * noise(2, 7) + 0.2 * noise(3, 2.2)
    t = (t - t.min()) / (t.max() - t.min())
    a = tint((44, 72, 52), (30, 54, 40), (66, 98, 68), t)
    rs = np.random.RandomState(7)
    im = Image.fromarray(a.astype('uint8'), 'RGB'); d = ImageDraw.Draw(im)
    for _ in range(520):  # травинки
        x, y = rs.randint(0, N), rs.randint(0, N)
        h = rs.randint(3, 7); col = (rs.randint(78, 112), rs.randint(120, 160), rs.randint(70, 100))
        for dx in (-N, 0, N):
            for dy in (-N, 0, N):
                d.line([(x + dx, y + dy), (x + dx + rs.randint(-2, 3), y + dy - h)], fill=col, width=1)
    for _ in range(40):  # цветы
        x, y = rs.randint(0, N), rs.randint(0, N)
        col = [(225, 200, 90), (200, 120, 160), (230, 230, 240)][rs.randint(0, 3)]
        d.point((x, y), fill=col)
    im.save(os.path.join(out, 'g_grass.png'))

def rock():
    t = 0.45 * noise(11, 14) + 0.35 * noise(12, 5) + 0.2 * noise(13, 1.8)
    t = (t - t.min()) / (t.max() - t.min())
    a = tint((92, 88, 84), (66, 62, 62), (126, 120, 112), t)
    rs = np.random.RandomState(21)
    im = Image.fromarray(a.astype('uint8'), 'RGB'); d = ImageDraw.Draw(im)
    for _ in range(26):  # трещины и камешки
        x, y = rs.randint(0, N), rs.randint(0, N)
        pts = [(x, y)]
        for k in range(rs.randint(3, 6)):
            x += rs.randint(-12, 13); y += rs.randint(-12, 13); pts.append((x, y))
        for dx in (-N, 0, N):
            for dy in (-N, 0, N):
                d.line([(px + dx, py + dy) for px, py in pts], fill=(48, 46, 48), width=1)
    for _ in range(70):
        x, y = rs.randint(0, N), rs.randint(0, N); r = rs.randint(2, 5)
        c = rs.randint(100, 140)
        for dx in (-N, 0, N):
            for dy in (-N, 0, N):
                d.ellipse([x - r + dx, y - r + dy, x + r + dx, y + r + dy], fill=(c, c - 4, c - 10))
    im.save(os.path.join(out, 'g_rock.png'))

def snow():
    t = 0.5 * noise(31, 20) + 0.3 * noise(32, 8) + 0.2 * noise(33, 2.5)
    t = (t - t.min()) / (t.max() - t.min())
    a = tint((142, 160, 184), (112, 132, 160), (178, 196, 218), t)
    rs = np.random.RandomState(41)
    im = Image.fromarray(a.astype('uint8'), 'RGB'); d = ImageDraw.Draw(im)
    for _ in range(90):
        x, y = rs.randint(0, N), rs.randint(0, N)
        d.point((x, y), fill=(255, 255, 255))
        if rs.rand() < 0.3:
            d.point((x + 1, y), fill=(240, 248, 255))
    im.save(os.path.join(out, 'g_snow.png'))

def ash():
    t = 0.5 * noise(51, 16) + 0.3 * noise(52, 6) + 0.2 * noise(53, 2)
    t = (t - t.min()) / (t.max() - t.min())
    a = tint((58, 52, 54), (36, 32, 36), (86, 78, 76), t)
    rs = np.random.RandomState(61)
    im = Image.fromarray(a.astype('uint8'), 'RGB'); d = ImageDraw.Draw(im)
    for _ in range(6):   # трещины с лавой
        x, y = rs.randint(0, N), rs.randint(0, N)
        pts = [(x, y)]
        for k in range(rs.randint(3, 6)):
            x += rs.randint(-14, 15); y += rs.randint(-14, 15); pts.append((x, y))
        for dx in (-N, 0, N):
            for dy in (-N, 0, N):
                pp = [(px + dx, py + dy) for px, py in pts]
                d.line(pp, fill=(90, 32, 16), width=2); d.line(pp, fill=(200, 90, 28), width=1)
    for _ in range(60):
        x, y = rs.randint(0, N), rs.randint(0, N)
        d.point((x, y), fill=(255, 150, 60) if rs.rand() < 0.3 else (110, 100, 100))
    im.save(os.path.join(out, 'g_ash.png'))

def plaza():
    """Мощёная площадь селения, круглая с мягким краем, 480x480."""
    n = 480
    rs = np.random.RandomState(5)
    im = Image.new('RGBA', (n, n), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    cell = 24
    for gy in range(0, n, cell):
        for gx in range(0, n, cell):
            ox = (cell // 2) if (gy // cell) % 2 else 0
            x0 = gx + ox + rs.randint(-1, 2); y0 = gy + rs.randint(-1, 2)
            c = rs.randint(112, 150)
            d.rounded_rectangle([x0, y0, x0 + cell - 3, y0 + cell - 3], radius=5, fill=(c, int(c * 0.93), int(c * 0.80), 255))
    arr = np.array(im)
    yy, xx = np.mgrid[0:n, 0:n]
    dist = np.hypot(xx - n / 2 + .5, yy - n / 2 + .5) / (n / 2)
    wobble = 1 + 0.03 * np.sin(np.arctan2(yy - n / 2, xx - n / 2) * 7)
    a = np.clip((0.97 - dist * wobble) / 0.12, 0, 1)
    arr[..., 3] = (arr[..., 3] * a).astype('uint8')
    arr[..., :3] = (arr[..., :3] * (0.82 + 0.18 * np.clip(1 - dist, 0, 1)[..., None])).astype('uint8')
    Image.fromarray(arr, 'RGBA').save(os.path.join(out, 'plaza.png'))

def ground_shadow(c, cx, cy, rx, ry, k=70):
    c.ell(cx, cy, rx, ry, (0, 0, 0, k))

def oak(seed):
    rs = random.Random(seed); c = Canvas(112, 128)
    ground_shadow(c, 56, 118, 34, 8)
    c.rect(50, 64, 62, 118, rgb('4a3624'), r=3); c.rect(53, 64, 57, 116, rgb('5d452f'))
    for (x, y, r, k) in [(34, 58, 26, -.25), (78, 58, 26, -.25), (56, 40, 32, -.1), (44, 28, 24, .05), (70, 30, 24, .05), (56, 56, 28, -.2)]:
        c.ell(x, y, r, r * .9, shade(rgb('2f6a3e'), k))
    for _ in range(22):
        x = rs.uniform(24, 90); y = rs.uniform(16, 66)
        c.ell(x, y, rs.uniform(4, 8), rs.uniform(3, 6), shade(rgb('4f9a55'), rs.uniform(-.1, .25)))
    return c.done()

def pine(seed, snowy):
    c = Canvas(88, 136)
    ground_shadow(c, 44, 128, 26, 6)
    c.rect(40, 100, 48, 128, rgb('4a3624'))
    base = rgb('27503a') if not snowy else rgb('2d5a48')
    for i, (y, w) in enumerate([(98, 36), (76, 30), (54, 24), (32, 17), (14, 10)]):
        c.poly([(44 - w, y), (44 + w, y), (44, y - 28)], shade(base, .05 * i))
        if snowy:
            c.poly([(44 - w * .75, y - 6), (44 + w * .75, y - 6), (44, y - 28)], rgb('e8f1fa'))
            c.poly([(44 - w, y), (44 + w, y), (44 + w * .8, y - 5), (44 - w * .8, y - 5)], shade(base, .05 * i))
    return c.done()

def dead(seed):
    rs = random.Random(seed); c = Canvas(96, 120)
    ground_shadow(c, 48, 112, 22, 6)
    c.line([(48, 112), (47, 60), (46, 20)], rgb('3a3028'), 7)
    for (x0, y0, x1, y1) in [(47, 80, 22, 56), (47, 66, 76, 40), (46, 44, 28, 22), (46, 36, 66, 14), (22, 56, 12, 44), (76, 40, 86, 30)]:
        c.line([(x0, y0), (x1, y1)], rgb('3a3028'), 4)
    c.line([(48, 112), (47, 60)], rgb('55483a'), 2)
    return c.done()

def rocks(seed, snowy=False):
    rs = random.Random(seed); c = Canvas(64, 48)
    ground_shadow(c, 32, 42, 26, 6)
    for (x, y, rx, ry) in [(24, 32, 18, 13), (42, 34, 14, 10), (34, 26, 12, 10)]:
        c.ell(x, y, rx, ry, rgb('6b7078'), outline=rgb('40444a'), ow=1)
        c.ell(x - 3, y - 3, rx * .6, ry * .55, rgb('8a909a'))
        if snowy:
            c.ell(x, y - ry * .5, rx * .8, ry * .45, rgb('eef5fb'))
    return c.done()

def ashtree(seed):
    c = Canvas(96, 120)
    ground_shadow(c, 48, 112, 22, 6)
    c.line([(48, 112), (47, 60), (46, 20)], rgb('221c20'), 7)
    for (x0, y0, x1, y1) in [(47, 80, 22, 56), (47, 66, 76, 40), (46, 44, 28, 22), (46, 36, 66, 14)]:
        c.line([(x0, y0), (x1, y1)], rgb('221c20'), 4)
    for (x, y) in [(22, 56), (76, 40), (28, 22), (66, 14), (46, 20)]:
        c.glow(x, y, 6, (255, 120, 40, 120)); c.ell(x, y, 2, 2, rgb('ff9a3a'))
    return c.done()

def emberrock(seed):
    c = Canvas(64, 48)
    ground_shadow(c, 32, 42, 26, 6)
    for (x, y, rx, ry) in [(24, 32, 18, 13), (42, 34, 14, 10), (34, 26, 12, 10)]:
        c.ell(x, y, rx, ry, rgb('3a3438'), outline=rgb('1c181c'), ow=1)
        c.ell(x - 3, y - 3, rx * .6, ry * .55, rgb('524a50'))
    c.line([(18, 34), (28, 28), (36, 32)], rgb('ff7a2a'), 1.6)
    return c.done()

def bush(seed):
    c = Canvas(56, 40)
    ground_shadow(c, 28, 34, 20, 5)
    for (x, y, r) in [(16, 24, 11), (28, 20, 13), (40, 25, 11)]:
        c.ell(x, y, r, r * .85, rgb('2f6a3e'))
    for (x, y) in [(16, 20), (30, 15), (40, 22), (24, 24)]:
        c.ell(x, y, 5, 4, rgb('4f9a55'))
    for (x, y) in [(20, 26), (34, 22)]:
        c.ell(x, y, 1.8, 1.8, rgb('d84a5a'))
    return c.done()

def house(kind):
    c = Canvas(144, 128)
    ground_shadow(c, 72, 118, 54, 9)
    if kind == 0:   # деревянный дом с соломенной крышей
        wall, roof, door = rgb('8a6a46'), rgb('b89a4e'), rgb('4a3220')
    elif kind == 1:  # каменный дом с тёмной крышей
        wall, roof, door = rgb('8e8a82'), rgb('6a4640'), rgb('3e2c20')
    elif kind == 2:  # северный дом со снежной крышей
        wall, roof, door = rgb('7a5a3e'), rgb('dfe9f2'), rgb('3a2a1c')
    else:            # дом из чёрного камня с огненной крышей
        wall, roof, door = rgb('4a4448'), rgb('8a2a1a'), rgb('2a1a14')
    c.rect(22, 58, 122, 116, wall, outline=shade(wall, -.45), ow=1.5)
    for y in range(64, 116, 10):
        c.line([(23, y), (121, y)], shade(wall, -.18), 1)
    c.poly([(10, 64), (72, 14), (134, 64)], roof, outline=shade(roof, -.5))
    for i in range(1, 5):
        c.line([(10 + i * 8, 64 - i * 8), (134 - i * 8, 64 - i * 8)], shade(roof, -.2), 1)
    if kind == 2:
        c.ell(72, 20, 12, 6, rgb('f6fbff'))
    if kind == 3:
        c.glow(72, 44, 16, (255, 120, 40, 70))
    c.rect(62, 82, 84, 116, door, r=3, outline=shade(door, -.5), ow=1)
    c.ell(80, 100, 1.6, 1.6, rgb('e0b85c'))
    c.rect(34, 78, 52, 94, rgb('e8c773'), outline=shade(wall, -.5), ow=1.5)
    c.line([(43, 78), (43, 94)], shade(wall, -.5), 1); c.line([(34, 86), (52, 86)], shade(wall, -.5), 1)
    c.rect(94, 78, 112, 94, rgb('e8c773'), outline=shade(wall, -.5), ow=1.5)
    c.line([(103, 78), (103, 94)], shade(wall, -.5), 1); c.line([(94, 86), (112, 86)], shade(wall, -.5), 1)
    c.rect(98, 24, 110, 46, rgb('6a6a6a'), outline=rgb('3c3c3c'), ow=1)
    return c.done()

def castle():
    c = Canvas(220, 170)
    ground_shadow(c, 110, 158, 96, 12)
    stone = rgb('8a8a92'); dk = shade(stone, -.3)
    def tower(x0, x1, top):
        c.rect(x0, top, x1, 150, stone, outline=dk, ow=1.5)
        for k in range(int((x1 - x0) // 12)):
            c.rect(x0 + k * 12 + 1, top - 10, x0 + k * 12 + 8, top, stone, outline=dk, ow=1)
        for y in range(top + 12, 146, 14):
            c.line([(x0 + 1, y), (x1 - 1, y)], shade(stone, -.15), 1)
        c.rect((x0 + x1) / 2 - 4, top + 22, (x0 + x1) / 2 + 4, top + 42, rgb('1c1f2a'), r=3)
    tower(18, 62, 50); tower(158, 202, 50)
    c.rect(54, 82, 166, 150, shade(stone, .05), outline=dk, ow=1.5)
    for k in range(9):
        c.rect(56 + k * 12.5, 72, 56 + k * 12.5 + 8, 82, stone, outline=dk, ow=1)
    for y in range(90, 146, 14):
        c.line([(55, y), (165, y)], shade(stone, -.15), 1)
    c.rect(94, 104, 126, 150, rgb('3a2a1c'), r=14, outline=dk, ow=1.5)
    c.line([(110, 108), (110, 150)], rgb('22180f'), 2)
    c.line([(98, 128), (122, 128)], rgb('22180f'), 2)
    c.rect(106, 6, 110, 62, rgb('6a4a2a'))
    c.poly([(110, 8), (150, 18), (110, 34)], rgb('c0392b'), outline=rgb('6a1a12'))
    c.ell(130, 21, 5, 5, rgb('f0c24a'))
    for x in (40, 180):
        c.poly([(x - 28, 50), (x, 14), (x + 28, 50)], rgb('7a2a2a'), outline=rgb('3a1212'))
    return c.done()

def fountain():
    c = Canvas(96, 80)
    ground_shadow(c, 48, 66, 40, 9)
    c.ell(48, 52, 40, 16, rgb('7e8088'), outline=rgb('4a4c54'), ow=1.5)
    c.ell(48, 50, 34, 12, rgb('4fa3c9'))
    c.ell(48, 48, 26, 8, rgb('7cc6e4'))
    c.rect(44, 22, 52, 50, rgb('8e9098'), outline=rgb('4a4c54'), ow=1)
    c.ell(48, 22, 10, 4, rgb('8e9098'), outline=rgb('4a4c54'), ow=1)
    for dx in (-10, 0, 10):
        c.line([(48, 20), (48 + dx, 8), (48 + dx * 1.6, 26)], rgb('bfe6f6'), 1.6)
    return c.done()

def campfire():
    c = Canvas(64, 64)
    ground_shadow(c, 32, 54, 22, 6)
    c.glow(32, 38, 26, (255, 150, 60, 90))
    for a in (20, -20):
        c.line([(32 - 18, 50 + a * .1), (32 + 18, 50 - a * .1)], rgb('4a3220'), 5)
    c.poly([(32, 18), (42, 46), (22, 46)], rgb('f0782a'))
    c.poly([(32, 28), (38, 46), (26, 46)], rgb('ffc440'))
    return c.done()

def torch():
    c = Canvas(24, 56)
    ground_shadow(c, 12, 52, 8, 3)
    c.rect(10, 20, 14, 52, rgb('5a4228'))
    c.glow(12, 16, 14, (255, 170, 70, 110))
    c.poly([(12, 4), (18, 18), (6, 18)], rgb('f0782a'))
    c.poly([(12, 9), (15, 18), (9, 18)], rgb('ffc440'))
    return c.done()

if __name__ == '__main__':
    grass(); rock(); snow(); ash(); plaza()
    for i in range(2): oak(i).save(os.path.join(out, f'd_oak{i}.png'))
    for i in range(2): pine(i, False).save(os.path.join(out, f'd_pine{i}.png'))
    for i in range(2): pine(i, True).save(os.path.join(out, f'd_spine{i}.png'))
    for i in range(2): dead(i).save(os.path.join(out, f'd_dead{i}.png'))
    rocks(1).save(os.path.join(out, 'd_rock0.png')); rocks(2).save(os.path.join(out, 'd_rock1.png'))
    rocks(3, True).save(os.path.join(out, 'd_srock0.png'))
    bush(1).save(os.path.join(out, 'd_bush0.png'))
    for k in range(4): house(k).save(os.path.join(out, f'd_house{k}.png'))
    for i in range(2): ashtree(i).save(os.path.join(out, f'd_ashtree{i}.png'))
    emberrock(1).save(os.path.join(out, 'd_erock0.png')); emberrock(2).save(os.path.join(out, 'd_erock1.png'))
    castle().save(os.path.join(out, 'd_castle.png')); fountain().save(os.path.join(out, 'd_fountain.png')); campfire().save(os.path.join(out, 'd_fire.png')); torch().save(os.path.join(out, 'd_torch.png'))
    # листы для просмотра
    os.makedirs('/tmp/shots', exist_ok=True)
    tiles = [Image.open(os.path.join(out, f)).convert('RGB') for f in ('g_grass.png', 'g_rock.png', 'g_snow.png')]
    sh = Image.new('RGB', (256 * 6, 256 * 2))
    for i, t in enumerate(tiles):
        for k in range(2):
            for j in range(2):
                sh.paste(t, ((i * 2 + k) * 256, j * 256))
    sh.save('/tmp/shots/terrain.png')
    names = [f for f in sorted(os.listdir(out)) if f.startswith('d_')]
    sh2 = Image.new('RGBA', (1100, 420), (60, 70, 64, 255)); x = 8; y = 8; rowh = 0
    for f in names:
        im = Image.open(os.path.join(out, f)).convert('RGBA')
        if x + im.width > 1090: x = 8; y += rowh + 8; rowh = 0
        sh2.alpha_composite(im, (x, y)); x += im.width + 8; rowh = max(rowh, im.height)
    sh2.save('/tmp/shots/decor.png')
