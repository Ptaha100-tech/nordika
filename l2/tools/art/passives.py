"""Иконки пассивных умений (временные, нарисованы кодом: заменить на нарисованные ИИ).
Запуск: python3 passives.py <папка icons>"""
import sys, math
from PIL import Image, ImageDraw, ImageFilter
S = 4; N = 96 * S
def C(h, a=255): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (a,)

def badge(col):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.ellipse((6, 6, N - 6, N - 6), fill=C('#9fb2c8'))               # серебряное кольцо
    d.ellipse((16, 16, N - 16, N - 16), fill=C('#1b2538'))
    for i in range(60, 0, -3):                                        # мягкое свечение цвета умения
        k = i / 60; a = int(70 * (1 - k))
        d.ellipse((N / 2 - i * 2.8, N / 2 - i * 2.8, N / 2 + i * 2.8, N / 2 + i * 2.8), fill=C(col, a))
    d.ellipse((16, 16, N - 16, N - 16), outline=C('#5f7490'), width=5)
    return im

def pt(x, y): return (N * x, N * y)

def glyph(kind, col):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    main, hi, dk = C(col), C('#ffffff', 200), C('#0d1320')
    if kind == 'heart':
        d.ellipse((N * .24, N * .26, N * .52, N * .54), fill=main); d.ellipse((N * .48, N * .26, N * .76, N * .54), fill=main)
        d.polygon([pt(.25, .46), pt(.75, .46), pt(.5, .78)], fill=main)
    elif kind == 'sword':
        d.polygon([pt(.7, .2), pt(.78, .28), pt(.36, .66), pt(.28, .58)], fill=C('#e8eef6'))
        d.polygon([pt(.7, .2), pt(.78, .28), pt(.74, .32), pt(.66, .24)], fill=hi)
        d.rectangle((N * .26, N * .6, N * .4, N * .66), fill=main); d.polygon([pt(.3, .64), pt(.36, .7), pt(.24, .8), pt(.2, .76)], fill=C('#8a5a2b'))
    elif kind == 'shield':
        d.polygon([pt(.28, .26), pt(.72, .26), pt(.72, .52), pt(.5, .8), pt(.28, .52)], fill=main)
        d.polygon([pt(.34, .32), pt(.66, .32), pt(.66, .5), pt(.5, .7), pt(.34, .5)], fill=C('#1b2538'))
        d.polygon([pt(.5, .34), pt(.62, .34), pt(.62, .49), pt(.5, .65)], fill=C(col, 180))
    elif kind == 'flame':
        d.polygon([pt(.5, .18), pt(.68, .42), pt(.72, .62), pt(.6, .78), pt(.4, .78), pt(.28, .62), pt(.34, .44), pt(.44, .5)], fill=main)
        d.polygon([pt(.5, .42), pt(.6, .6), pt(.56, .74), pt(.44, .74), pt(.4, .6)], fill=C('#ffe28a'))
    elif kind == 'gem':
        d.polygon([pt(.5, .2), pt(.76, .42), pt(.5, .8), pt(.24, .42)], fill=main)
        d.polygon([pt(.5, .2), pt(.76, .42), pt(.5, .44), pt(.24, .42)], fill=C('#ffffff', 90))
        d.line([pt(.5, .44), pt(.5, .8)], fill=C('#ffffff', 120), width=6)
    elif kind == 'star':
        pts = []
        for i in range(8):
            r = .3 if i % 2 == 0 else .1; a = math.pi / 4 * i - math.pi / 2; pts.append(pt(.5 + r * math.cos(a), .5 + r * math.sin(a)))
        d.polygon(pts, fill=main); d.ellipse((N * .44, N * .44, N * .56, N * .56), fill=C('#ffffff', 220))
    elif kind == 'ward':
        for r, w in ((.3, 12), (.2, 10), (.1, 8)):
            d.ellipse((N * (.5 - r), N * (.5 - r), N * (.5 + r), N * (.5 + r)), outline=main, width=w)
        d.ellipse((N * .46, N * .46, N * .54, N * .54), fill=C('#ffffff', 220))
    elif kind == 'moon':
        d.ellipse((N * .26, N * .22, N * .74, N * .7), fill=main); d.ellipse((N * .38, N * .16, N * .84, N * .62), fill=C('#1b2538'))
        for x, y in ((.34, .76), (.5, .8), (.66, .76)): d.ellipse((N * (x - .04), N * (y - .04), N * (x + .04), N * (y + .04)), fill=C('#cfe4ff'))
    elif kind == 'cross':
        d.rectangle((N * .43, N * .24, N * .57, N * .76), fill=main); d.rectangle((N * .24, N * .43, N * .76, N * .57), fill=main)
        d.ellipse((N * .44, N * .44, N * .56, N * .56), fill=C('#ffffff', 230))
    return im

ICONS = {50: ('heart', '#e85a5a'), 51: ('sword', '#e0b04a'), 52: ('shield', '#9fb2c8'), 53: ('flame', '#ff8a3a'),
         54: ('gem', '#5aa8ff'), 55: ('star', '#b88cff'), 56: ('ward', '#5ad0e0'), 57: ('moon', '#8aa8ff'), 58: ('cross', '#6be08a')}
if __name__ == '__main__':
    out = sys.argv[1]
    for sid, (k, col) in ICONS.items():
        im = badge(col); im.alpha_composite(glyph(k, col)); im.resize((96, 96), Image.LANCZOS).save(f'{out}/s_{sid}.png')
    print('ok', len(ICONS))
