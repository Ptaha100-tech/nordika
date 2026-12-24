"""Вырезает героев и монстров из листов, нарисованных нейросетью, и готовит спрайты для игры.
Запуск: python3 import_ai.py <лист_героев> <лист_монстров> <папка_вывода> [отладка]
Фон листов ровный тёмно-серо-зелёный: ключуем по цвету, убираем падающие тени (игра рисует свои)."""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

def load(p): return Image.open(p).convert('RGB')

def bg_color(a):
    h, w, _ = a.shape
    ring = np.concatenate([a[:30].reshape(-1, 3), a[-30:].reshape(-1, 3), a[:, :30].reshape(-1, 3), a[:, -30:].reshape(-1, 3)])
    return np.median(ring, axis=0)

def cut(im, thr=30, min_area=4000, attach=140):
    """Возвращает список (срез, маска) отдельных спрайтов. Крупные фигуры находим сами по себе,
    мелкие детали рядом (искры, огонь, усы) приклеиваем к ближайшей фигуре."""
    a = np.asarray(im).astype(np.float32)
    bg = bg_color(a)
    dist = np.linalg.norm(a - bg, axis=-1)
    fg = ndi.binary_opening(dist > thr, iterations=2)
    fg = ndi.binary_closing(fg, iterations=3)
    lab, n = ndi.label(fg)
    sizes = ndi.sum(fg, lab, range(1, n + 1))
    big = [i + 1 for i, sz in enumerate(sizes) if sz >= min_area * 4]
    if not big:
        return a, bg, dist, []
    keep = np.isin(lab, big)
    d_big, idx = ndi.distance_transform_edt(~keep, return_indices=True)
    nearest = lab[idx[0], idx[1]]
    owner = np.where(fg & (d_big <= attach), nearest, 0)
    owner = np.where(keep, lab, owner)
    objs = []
    for i, sl in enumerate(ndi.find_objects(owner), 1):
        if sl is None or i not in big: continue
        objs.append((sl, owner[sl] == i))
    return a, bg, dist, objs

def alpha_for(a, bg, dist, sl, comp):
    """Мягкая прозрачность: сам силуэт непрозрачен, у края плавный переход; тень и фон убираем."""
    sub = a[sl]; d = dist[sl]
    # заливаем дырки внутри силуэта (например, просветы между ног не трогаем, а тёмные глаза и контур оставляем)
    solid = ndi.binary_fill_holes(comp)
    core = ndi.binary_erosion(solid, iterations=2)
    edge = ndi.binary_dilation(solid, iterations=3) & ~core
    al = np.zeros(d.shape, np.float32)
    al[core] = 1.0
    soft = np.clip((d - 18) / 22.0, 0, 1)
    al[edge] = np.maximum(al[edge], soft[edge]) * (ndi.binary_dilation(solid, iterations=3)[edge])
    return al

def sprite(a, bg, dist, sl, comp, size, foot_pad=0.04, fill=0.94, extra_h=0.0):
    al = alpha_for(a, bg, dist, sl, comp)
    rgb = a[sl].copy()
    # на краю цвет «подтягиваем» к цвету контура, чтобы не было светлой каймы от фона
    outline = np.array([14, 12, 18], np.float32)
    k = np.clip(1.0 - al, 0, 1)[..., None]
    mix = np.where((al > 0) & (al < 1))[0]
    rgb = np.where(((al > 0) & (al < 1))[..., None], rgb * al[..., None] + outline * (1 - al[..., None]), rgb)
    rgba = np.dstack([rgb, al * 255]).astype(np.uint8)
    im = Image.fromarray(rgba, 'RGBA')
    bb = im.getbbox()
    im = im.crop(bb)
    w, h = im.size
    s = min(size * fill / max(w, 1), size * (1 - foot_pad) / max(h, 1))
    nw, nh = max(1, round(w * s)), max(1, round(h * s))
    im = im.resize((nw, nh), Image.LANCZOS)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.alpha_composite(im, ((size - nw) // 2, size - nh - int(size * foot_pad)))
    return out

def rows(objs, tol=0.6):
    """Группируем объекты по рядам по вертикальному центру."""
    items = []
    for sl, comp in objs:
        cy = (sl[0].start + sl[0].stop) / 2; hh = sl[0].stop - sl[0].start
        items.append((cy, hh, sl, comp))
    items.sort(key=lambda t: t[0])
    out = []; cur = []
    for it in items:
        if cur and abs(it[0] - np.mean([c[0] for c in cur])) > tol * np.median([c[1] for c in cur]):
            out.append(cur); cur = []
        cur.append(it)
    if cur: out.append(cur)
    return [sorted(r, key=lambda t: t[2][1].start) for r in out]

def fit(a, bg, dist, sl, comp, w, h, fill=0.96, foot_pad=0.03):
    """Спрайт любой формы вписываем в холст w×h, низ по центру (для домов, деревьев и т. п.)."""
    al = alpha_for(a, bg, dist, sl, comp)
    rgb = a[sl].copy()
    outline = np.array([14, 12, 18], np.float32)
    edge = ((al > 0) & (al < 1))[..., None]
    rgb = np.where(edge, rgb * al[..., None] + outline * (1 - al[..., None]), rgb)
    im = Image.fromarray(np.dstack([rgb, al * 255]).astype(np.uint8), 'RGBA')
    im = im.crop(im.getbbox())
    iw, ih = im.size
    s = min(w * fill / iw, h * (1 - foot_pad) / ih)
    im = im.resize((max(1, round(iw * s)), max(1, round(ih * s))), Image.LANCZOS)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    out.alpha_composite(im, ((w - im.size[0]) // 2, h - im.size[1] - int(h * foot_pad)))
    return out

def region_shift(im, hue_lo, hue_hi, deg, sat=1.0, val=1.0, min_sat=0.25):
    """Перекраска только тех пикселей, чей оттенок в диапазоне (например, красная черепица)."""
    r, g, b, al = im.split()
    hsv = np.asarray(Image.merge('RGB', (r, g, b)).convert('HSV')).astype(np.float32)
    h = hsv[..., 0] * 360 / 255; sa = hsv[..., 1] / 255
    if hue_lo <= hue_hi: m = (h >= hue_lo) & (h <= hue_hi)
    else: m = (h >= hue_lo) | (h <= hue_hi)
    m &= sa > min_sat
    hsv[..., 0] = np.where(m, ((h + deg) % 360) * 255 / 360, hsv[..., 0])
    hsv[..., 1] = np.where(m, np.clip(hsv[..., 1] * sat, 0, 255), hsv[..., 1])
    hsv[..., 2] = np.where(m, np.clip(hsv[..., 2] * val, 0, 255), hsv[..., 2])
    rgb = Image.fromarray(hsv.astype(np.uint8), 'HSV').convert('RGB')
    return Image.merge('RGBA', (*rgb.split(), al))

def darken(im, k):
    r, g, b, al = im.split()
    f = lambda c: c.point(lambda x: int(x * k))
    return Image.merge('RGBA', (f(r), f(g), f(b), al))

def hue_shift(im, deg, sat=1.0, val=1.0):
    r, g, b, al = im.split()
    hsv = Image.merge('RGB', (r, g, b)).convert('HSV')
    h, sa, v = hsv.split()
    h = h.point(lambda x: (x + int(deg / 360.0 * 255)) % 256)
    sa = sa.point(lambda x: min(255, int(x * sat)))
    v = v.point(lambda x: min(255, int(x * val)))
    out = Image.merge('HSV', (h, sa, v)).convert('RGB')
    return Image.merge('RGBA', (*out.split(), al))

# ряд, столбец на листе монстров -> номер монстра в игре
MON_MAP = {(0, 0): 1, (0, 1): 2, (0, 2): 3, (0, 3): 4,
           (1, 0): 5, (1, 1): 6, (1, 2): 7, (1, 3): 8,
           (2, 0): 9, (2, 1): 10, (2, 2): 11, (2, 3): 12,
           (3, 0): 13, (3, 1): 14, (3, 2): 15, (3, 4): 16,
           (4, 0): 17, (4, 1): 18, (4, 3): 19, (4, 2): 20, (4, 4): 22}

# номер жителя в игре -> номер фигуры на листе жителей (ряд*5 + столбец)
NPC_MAP = {1: 0, 2: 4, 3: 7, 4: 2, 5: 6, 6: 8, 7: 9, 8: 10, 9: 1, 10: 14, 11: 13, 12: 12, 13: 3, 14: 5, 15: 8, 16: 11}

def run_npcs(path, outdir, dbg):
    a, bg, dist, objs = cut(load(path))
    rs = rows(objs); flat = [t for r in rs for t in r]
    print('жители: фигур', len(flat), [len(r) for r in rs])
    for tpl, i in NPC_MAP.items():
        cy, hh, sl, comp = flat[i]
        im = sprite(a, bg, dist, sl, comp, 128, fill=0.9)
        if tpl == 15:                      # вторая проводница: другой плащ
            im = hue_shift(im, 110, 1.0, 1.0)
        im.save(os.path.join(outdir, f'n_{tpl}.png'))

def run_village(path, outdir, dbg):
    a, bg, dist, objs = cut(load(path))
    rs = rows(objs)
    print('деревня: рядов', len(rs), [len(r) for r in rs])
    g = lambda r, c: rs[r][c]
    def mk(rc, w, h, name, post=None):
        cy, hh, sl, comp = g(*rc)
        im = fit(a, bg, dist, sl, comp, w, h)
        if post: im = post(im)
        im.save(os.path.join(outdir, name + '.png'))
        return im
    H = (288, 256)
    thatch = [(0, 0), (0, 1), (2, 0), (3, 1)]
    red = [(2, 1), (2, 2), (3, 0)]
    for v, rc in enumerate(thatch): mk(rc, *H, f'd_house0_{v}')                      # Деревня Рассвета: соломенные крыши
    for v, rc in enumerate(red): mk(rc, *H, f'd_house1_{v}')                          # Грозовой Перевал: черепица
    ice = lambda im: region_shift(im, 340, 25, 200, 0.55, 1.15)                       # Ледяная Гавань: сине-белая крыша
    for v, rc in enumerate(red): mk(rc, *H, f'd_house2_{v}', ice)
    ash = lambda im: darken(region_shift(im, 340, 40, -8, 0.8, 0.7), 0.78)           # Пепельный Предел: тёмные
    for v, rc in enumerate([(2, 1), (3, 0), (2, 0)]): mk(rc, *H, f'd_house3_{v}', ash)
    mk((0, 2), 224, 256, 'd_oak0'); mk((0, 4), 224, 256, 'd_oak1'); mk((0, 3), 192, 256, 'd_oak2'); mk((3, 2), 224, 256, 'd_oak3')
    for v, rc in enumerate([(1, 0), (1, 1), (1, 2)]): mk(rc, 112, 80, f'd_bush{v}')
    mk((1, 3), 128, 96, 'd_rock0'); mk((1, 5), 128, 96, 'd_rock1')
    mk((1, 4), 192, 160, 'd_fountain'); mk((2, 5), 56, 128, 'd_torch'); mk((3, 3), 440, 340, 'd_castle')

def tint(im, rgb, k=0.45, mul=1.0):
    """Оттенок поверх картинки (для ступеней качества: лёд, пламя и т. п.); прозрачность не трогаем."""
    r, g, b, al = im.split()
    a = np.asarray(Image.merge('RGB', (r, g, b))).astype(np.float32)
    lum = a.mean(axis=-1, keepdims=True) / 255.0
    col = np.array(rgb, np.float32)[None, None, :]
    out = a * (1 - k) + (col * (0.45 + 0.9 * lum)) * k
    out = np.clip(out * mul, 0, 255).astype(np.uint8)
    return Image.merge('RGBA', (*Image.fromarray(out).split(), al))

def halo(im, rgb, rad=6, alpha=0.7):
    """Мягкое свечение вокруг значка."""
    from PIL import ImageFilter
    al = im.split()[3]
    g = al.filter(ImageFilter.GaussianBlur(rad)).point(lambda x: int(min(255, x * alpha * 1.6)))
    base = Image.new('RGBA', im.size, (*rgb, 0)); base.putalpha(g)
    base.alpha_composite(im)
    return base

def rounded(im, rad):
    from PIL import ImageDraw
    m = Image.new('L', im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, im.size[0] - 1, im.size[1] - 1], rad, fill=255)
    im = im.copy(); im.putalpha(Image.fromarray(np.minimum(np.asarray(im.split()[3]), np.asarray(m))))
    return im

ICE = (120, 190, 255); FIRE = (255, 120, 60); GOLD = (255, 214, 90); STONE = (150, 150, 150)

def run_biome(path, outdir, dbg):
    a, bg, dist, objs = cut(load(path))
    rs = rows(objs)
    print('природа: рядов', len(rs), [len(r) for r in rs])
    def mk(rc, w, h, name, flip=False):
        cy, hh, sl, comp = rs[rc[0]][rc[1]]
        im = fit(a, bg, dist, sl, comp, w, h)
        if flip: im = im.transpose(Image.FLIP_LEFT_RIGHT)
        im.save(os.path.join(outdir, name + '.png'))
    T = (224, 256); F = (192, 272); R = (128, 96)
    mk((0, 0), *T, 'd_dead0'); mk((0, 1), *T, 'd_dead1')
    mk((1, 1), *F, 'd_pine0'); mk((1, 1), *F, 'd_pine1', True)
    mk((1, 0), *R, 'd_rock2'); mk((3, 0), *R, 'd_rock3')
    for i in range(3): mk((0, 2 + i), *F, f'd_spine{i}')
    for i in range(3): mk((1, 2 + i), 160, 128, f'd_crystal{i}')
    mk((3, 1), *R, 'd_srock0')
    mk((2, 0), *T, 'd_ashtree0'); mk((2, 2), *T, 'd_ashtree1'); mk((2, 1), *F, 'd_ashtree2')
    # два вулканических камня в ряду 2 стоят правее пропуска
    k = len(rs[2])
    mk((2, k - 2), *R, 'd_erock0'); mk((2, k - 1), *R, 'd_erock1'); mk((3, 2), 160, 120, 'd_erock2')
    mk((3, 3), 128, 128, 'd_fire'); mk((3, 4), 56, 128, 'd_torch2')

def run_icons(path, outdir, dbg):
    img = load(path)
    a, bg, dist, objs = cut(img, thr=26, min_area=1500)
    # выбрасываем всё, что лежит внутри другой рамки (содержимое ячейки, не сама рамка)
    def inside(x, y):
        sx, sy = x[0][1], x[0][0]; ex, ey = sx.stop, sy.stop
        return sy.start >= y[0][0].start and ey <= y[0][0].stop and sx.start >= y[0][1].start and ex <= y[0][1].stop and x is not y
    objs = [o for o in objs if not any(inside(o, q) for q in objs)]
    rs = rows(objs, tol=0.5)
    print('иконки: рядов', len(rs), [len(r) for r in rs])
    cells = {}
    for ri, r in enumerate(rs):
        for ci, (cy, hh, sl, comp) in enumerate(r):
            cells[(ri, ci)] = sl
    def crop(rc, inset, skill=False, size=96):
        sl = cells[rc]
        y0, y1, x0, x1 = sl[0].start, sl[0].stop, sl[1].start, sl[1].stop
        w, h = x1 - x0, y1 - y0
        ix, iy = int(w * inset), int(h * inset)
        sub = img.crop((x0 + ix, y0 + iy, x1 - ix, y1 - iy))
        if skill:
            sub = sub.convert('RGBA').resize((size, size), Image.LANCZOS)
            return rounded(sub, size // 7)
        arr = np.asarray(sub).astype(np.float32)
        b = np.median(np.concatenate([arr[:6].reshape(-1, 3), arr[-6:].reshape(-1, 3)]), axis=0)
        d = np.linalg.norm(arr - b, axis=-1)
        fg = ndi.binary_opening(d > 24, iterations=1)
        lab, n = ndi.label(ndi.binary_dilation(fg, iterations=6))
        if n == 0: return Image.new('RGBA', (size, size))
        sizes = ndi.sum(fg, lab, range(1, n + 1)); k = 1 + int(np.argmax(sizes))
        comp = fg & (lab == k)
        sl2 = ndi.find_objects((lab == k).astype(int))[0]
        solid = ndi.binary_fill_holes(comp)
        al = np.clip((d - 14) / 22.0, 0, 1) * ndi.binary_dilation(solid, iterations=3)
        al = np.where(ndi.binary_erosion(solid, iterations=2), 1.0, al)
        rgba = np.dstack([arr, al * 255]).astype(np.uint8)
        im = Image.fromarray(rgba, 'RGBA'); im = im.crop(im.getbbox())
        sc = min(size * 0.9 / im.size[0], size * 0.9 / im.size[1])
        im = im.resize((max(1, round(im.size[0] * sc)), max(1, round(im.size[1] * sc))), Image.LANCZOS)
        out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        out.alpha_composite(im, ((size - im.size[0]) // 2, (size - im.size[1]) // 2))
        return out
    I = lambda rc: crop(rc, 0.12)
    save = lambda im, nm: im.save(os.path.join(outdir, nm + '.png'))
    # оружие и снаряжение по ступеням качества 0..4
    save(darken(I((0, 0)), 0.8), 'i_sword0'); save(I((0, 2)), 'i_sword1'); save(I((0, 3)), 'i_sword2')
    save(tint(I((0, 0)), ICE, 0.5), 'i_sword3'); save(I((0, 1)), 'i_sword4')
    save(I((1, 3)), 'i_staff0'); save(I((0, 4)), 'i_staff1'); save(I((1, 4)), 'i_staff2'); save(I((0, 6)), 'i_staff3'); save(I((0, 5)), 'i_staff4')
    save(I((1, 1)), 'i_helm0'); save(I((1, 0)), 'i_helm1'); save(I((1, 2)), 'i_helm2')
    save(tint(I((1, 0)), ICE, 0.5), 'i_helm3'); save(tint(I((1, 2)), FIRE, 0.45), 'i_helm4')
    save(I((2, 4)), 'i_armor0'); save(I((2, 0)), 'i_armor1'); save(I((2, 1)), 'i_armor2')
    save(tint(I((2, 1)), ICE, 0.5), 'i_armor3'); save(tint(I((2, 1)), FIRE, 0.5), 'i_armor4')
    save(I((2, 6)), 'i_boots0'); save(I((1, 5)), 'i_boots1'); save(I((1, 6)), 'i_boots2')
    save(tint(I((1, 6)), ICE, 0.5), 'i_boots3'); save(tint(I((2, 5)), FIRE, 0.4), 'i_boots4')
    # зелья
    save(I((4, 1)), 'i_hp1'); save(I((3, 0)), 'i_hp2'); save(halo(I((3, 0)), GOLD), 'i_hp3')
    save(I((4, 3)), 'i_mp1'); save(I((3, 1)), 'i_mp2'); save(halo(I((3, 1)), GOLD), 'i_mp3')
    # свитки усиления
    save(I((3, 6)), 'i_t230'); save(I((4, 5)), 'i_t231')
    # трофеи с монстров
    pelt, head, fang, claw, crys, bone, horn = (I((5, c)) for c in range(7))
    tr = {200: pelt, 201: claw, 202: bone, 203: tint(crys, STONE, 0.75), 204: fang, 205: tint(fang, ICE, 0.5),
          206: horn, 207: crys, 208: hue_shift(crys, 70, 1.0, 0.8), 209: hue_shift(crys, 130, 1.1, 1.0),
          210: tint(pelt, (230, 240, 255), 0.55), 211: tint(I((1, 0)), (150, 90, 50), 0.6, 0.85), 212: hue_shift(crys, -60, 1.0),
          213: tint(bone, (90, 90, 100), 0.6, 0.8), 214: halo(crys, ICE), 215: tint(I((1, 2)), ICE, 0.55),
          216: tint(fang, (90, 70, 60), 0.55, 0.75), 217: hue_shift(crys, 150, 1.2), 218: I((0, 5)), 219: tint(horn, FIRE, 0.5),
          220: halo(hue_shift(crys, 150, 1.3), FIRE), 221: tint(I((1, 2)), FIRE, 0.5)}
    for k, im in tr.items(): save(im, f'i_t{k}')
    # умения: 8 значков -> 36 умений (оттенок отличает близкие)
    S = [crop((6, c), 0.08, skill=True) for c in range(8)]
    SK = {1: (0, 0), 2: (4, 0), 3: (0, -22), 4: (0, 170), 5: (0, 35), 6: (0, 20), 7: (0, 200), 8: (0, 140), 9: (1, 0), 11: (6, 0),
          12: (5, 0), 13: (1, 0), 14: (3, 0), 15: (7, 55), 16: (5, 30), 17: (7, 40), 18: (5, -25), 19: (7, 0), 20: (1, -22), 21: (2, 0),
          22: (2, 40), 23: (7, 90), 24: (4, -20), 25: (0, 60), 26: (0, -45), 27: (1, 25), 28: (7, 100), 29: (3, 40), 30: (3, 110),
          31: (3, 75), 32: (2, -50), 33: (4, 30), 34: (1, 160), 35: (3, 150), 36: (3, -40)}
    for sid, (ic, deg) in SK.items():
        im = S[ic]
        if deg: im = hue_shift(im, deg, 1.0, 1.0)
        save(im, f's_{sid}')

if __name__ == '__main__' and sys.argv[1] in ('npcs', 'village', 'icons', 'biome'):
    os.makedirs(sys.argv[3], exist_ok=True)
    {'npcs': run_npcs, 'village': run_village, 'icons': run_icons, 'biome': run_biome}[sys.argv[1]](sys.argv[2], sys.argv[3], False)
elif __name__ == '__main__':
    heroes, mons, outdir = sys.argv[1:4]
    os.makedirs(outdir, exist_ok=True)
    dbg = len(sys.argv) > 4 and sys.argv[4] == 'dbg'
    for name, path in (('heroes', heroes), ('mons', mons)):
        a, bg, dist, objs = cut(load(path))
        rs = rows(objs)
        print(name, 'объектов', len(objs), 'рядов', len(rs), [len(r) for r in rs])
        if name == 'heroes':
            for k in range(2):           # ряд 0 — воины, ряд 1 — маги (ряд 2 — запасной вариант магов)
                for race in range(5):
                    cy, hh, sl, comp = rs[k][race]
                    sprite(a, bg, dist, sl, comp, 128, fill=0.86).save(os.path.join(outdir, f'c_{race}_{k}.png'))
        else:
            for (r, c), mid in MON_MAP.items():
                cy, hh, sl, comp = rs[r][c]
                sprite(a, bg, dist, sl, comp, 160, fill=0.88).save(os.path.join(outdir, f'm_{mid}.png'))
            # «Хранитель вулкана»: корона из льда перекрашена в лаву
            cy, hh, sl, comp = rs[3][3]
            ice = sprite(a, bg, dist, sl, comp, 160, fill=0.88)
            hue_shift(ice, -170, 1.25, 1.0).save(os.path.join(outdir, 'm_21.png'))
        if dbg:
            d = Image.fromarray(a.astype(np.uint8))
            from PIL import ImageDraw
            dr = ImageDraw.Draw(d)
            for ri, r in enumerate(rs):
                for ci, (cy, hh, sl, comp) in enumerate(r):
                    dr.rectangle([sl[1].start, sl[0].start, sl[1].stop, sl[0].stop], outline=(255, 60, 60), width=6)
            d.resize((1024, 1024)).save(os.path.join(outdir, f'debug_{name}.png'))
