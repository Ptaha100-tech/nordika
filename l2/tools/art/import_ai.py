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

if __name__ == '__main__':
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
