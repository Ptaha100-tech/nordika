"""Здания и украшения городов рас из листа нейросети: python3 town_art.py <лист> <папка client/art/world> [отладка]
Каждый объект вырезается по рамке (рамки заданы вручную по листу 2576×2576), фон убирается по цвету,
остаётся самая большая связная фигура с мелкими деталями рядом."""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import import_ai as I

K = 2.0   # рамки заданы на уменьшенном вдвое листе (1288 px)
BOX = {   # имя: (x0, y0, x1, y1) на листе 1288 px, высота холста
 'hu_big': (160, 1080, 316, 1238, 256), 'hu_chapel': (393, 1035, 525, 1240, 400), 'hu_red': (490, 975, 618, 1122, 256), 'hu_small': (528, 1128, 637, 1236, 256),
 'hu_fountain': (278, 885, 412, 975, 176),
 'el_lotus': (1058, 1048, 1247, 1236, 288), 'el_tower': (722, 1072, 862, 1237, 400), 'el_tree': (890, 1072, 1028, 1237, 400), 'el_fountain': (898, 828, 1042, 962, 192),
 'dw_house': (670, 468, 862, 632, 256), 'dw_forge': (884, 388, 1012, 622, 330), 'dw_gear': (1118, 332, 1236, 496, 330), 'dw_mine': (1103, 498, 1246, 632, 256),
 'dw_machine': (1018, 32, 1238, 238, 220),
 'or_big': (398, 432, 634, 632, 256), 'or_tepee': (52, 445, 196, 632, 256), 'or_tower': (290, 438, 398, 628, 400), 'or_tent': (190, 448, 292, 552, 200),
 'or_cauldron': (425, 28, 622, 218, 220),
}

# куски соседних рисунков, попавшие в рамку: закрашиваются фоном до разбора (рамки на листе 1288 px)
EXCL = {'el_lotus': [(1058, 1040, 1125, 1100)], 'el_fountain': [(890, 820, 922, 885)], 'dw_house': [(668, 462, 776, 500)],
        'or_big': [(400, 426, 470, 454), (522, 426, 640, 454)], 'or_cauldron': [(420, 200, 472, 222)], 'dw_mine': [(1240, 640, 1250, 650)]}

def grab(im, box, thr=34, ex=()):
    x0, y0, x1, y1 = [int(v * K) for v in box[:4]]
    sub = im.crop((x0, y0, x1, y1)); a = np.asarray(sub).astype(np.float32)
    bg = I.bg_color(np.asarray(im).astype(np.float32))
    for (ex0, ey0, ex1, ey1) in ex:
        a[max(0, int(ey0 * K) - y0):max(0, int(ey1 * K) - y0), max(0, int(ex0 * K) - x0):max(0, int(ex1 * K) - x0)] = bg
    dist = np.linalg.norm(a - bg, axis=-1)
    fg = ndi.binary_opening(dist > thr, iterations=2); fg = ndi.binary_closing(fg, iterations=2)
    lab, n = ndi.label(fg)
    if n == 0: return None
    sizes = ndi.sum(fg, lab, range(1, n + 1)); big = int(np.argmax(sizes)) + 1
    keep = lab == big
    near = ndi.binary_dilation(keep, iterations=14)
    for i in range(1, n + 1):          # мелкие детали рядом: флаг, дым, искры
        if i != big and sizes[i - 1] > 60 and (near & (lab == i)).any(): keep |= lab == i
    lab2, n2 = ndi.label(keep)          # обрывки у края рамки (куски соседних рисунков) убираем
    if n2 > 1:
        sz2 = ndi.sum(keep, lab2, range(1, n2 + 1)); main = int(np.argmax(sz2)) + 1
        for i in range(1, n2 + 1):
            if i == main: continue
            m = lab2 == i; ys_, xs_ = np.where(m)
            if sz2[i - 1] < 0.08 * sz2[main - 1] and (ys_.min() <= 3 or xs_.min() <= 3 or ys_.max() >= m.shape[0] - 4 or xs_.max() >= m.shape[1] - 4): keep &= ~m
    solid = ndi.binary_fill_holes(keep)
    core = ndi.binary_erosion(solid, iterations=2); edge = ndi.binary_dilation(solid, iterations=3) & ~core
    al = np.zeros(dist.shape, np.float32); al[core] = 1.0
    soft = np.clip((dist - 18) / 22.0, 0, 1); al[edge] = np.maximum(al[edge], soft[edge])
    rgb = a.copy(); outline = np.array([14, 12, 18], np.float32)
    m = ((al > 0) & (al < 1))[..., None]; rgb = np.where(m, rgb * al[..., None] + outline * (1 - al[..., None]), rgb)
    out = np.dstack([np.clip(rgb, 0, 255), al * 255]).astype(np.uint8)
    ys, xs = np.where(out[..., 3] > 10)
    return Image.fromarray(out, 'RGBA').crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))

def canvas(sp, H, W=288, fill=0.94):
    """Кладёт рисунок на холст W×H: по ширине и высоте с запасом, основание у нижнего края (как у прежних домов)."""
    mw, mh = W * fill, H * 0.965
    k = min(mw / sp.width, mh / sp.height)
    r = sp.resize((max(1, round(sp.width * k)), max(1, round(sp.height * k))), Image.LANCZOS)
    c = Image.new('RGBA', (W, H), (0, 0, 0, 0)); c.alpha_composite(r, ((W - r.width) // 2, H - 6 - r.height))
    return c

def tinted(im, rgb, k, mul):
    a = np.asarray(im).astype(np.float32); t = np.array(rgb, np.float32)
    a[..., :3] = np.clip((a[..., :3] * (1 - k) + t * k) * mul, 0, 255)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')

def run(path, out, dbg=None):
    im = I.load(path); got = {}
    for k, b in BOX.items():
        g = grab(im, b, ex=EXCL.get(k, ())); assert g is not None, k
        W = 192 if 'fountain' in k or 'cauldron' in k or 'machine' in k else 288
        got[k] = canvas(g, b[4], W=W, fill=0.96 if W == 192 else 0.94)
    def save(n, im_): im_.save(os.path.join(out, n + '.png'))
    # Деревня Рассвета (люди) = город 1 → d_house11_*
    for i, k in enumerate(['hu_big', 'hu_chapel', 'hu_red', 'hu_small']): save('d_house11_%d' % i, got[k])
    save('d_fountain11', got['hu_fountain'])
    # Серебряная Роща (эльфы) = город 5 → 15
    flip = got['el_lotus'].transpose(Image.FLIP_LEFT_RIGHT)
    for i, im_ in enumerate([got['el_lotus'], got['el_tower'], flip, got['el_tree']]): save('d_house15_%d' % i, im_)
    save('d_fountain15', got['el_fountain'])
    # Сумеречная Цитадель (тёмные эльфы) = город 6 → 16: те же здания в сумеречных цветах
    for i, im_ in enumerate([got['el_lotus'], got['el_tower'], flip, got['el_tree']]): save('d_house16_%d' % i, tinted(im_, (96, 64, 150), 0.42, 0.78))
    save('d_fountain16', tinted(got['el_fountain'], (120, 70, 190), 0.45, 0.85))
    # Каменный Чертог (гномы) = город 7 → 17
    for i, k in enumerate(['dw_house', 'dw_forge', 'dw_gear', 'dw_mine']): save('d_house17_%d' % i, got[k])
    save('d_fountain17', got['dw_machine'])
    # Становище Клыка (орки) = город 8 → 18
    for i, k in enumerate(['or_big', 'or_tepee', 'or_tower', 'or_tent']): save('d_house18_%d' % i, got[k])
    save('d_fountain18', got['or_cauldron'])
    if dbg:
        keys = list(got); sheet = Image.new('RGBA', (6 * 300, 4 * 420), (60, 50, 70, 255))
        for n, k in enumerate(keys): sheet.alpha_composite(got[k], ((n % 6) * 300, (n // 6) * 420))
        sheet.convert('RGB').save(dbg)

if __name__ == '__main__':
    run(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
