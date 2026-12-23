"""Общие помощники для рисования спрайтов: рисуем в 4-кратном размере и уменьшаем, чтобы края были гладкими."""
from PIL import Image, ImageDraw, ImageFilter
import math, random

import os
OUT = int(os.environ.get('ART_OUT', '1'))  # во сколько раз крупнее итоговая картинка
LIGHT = os.environ.get('ART_LIGHT', '0') == '1'  # запекать объёмный свет
S = 4 * OUT  # коэффициент сглаживания

def rgb(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def shade(c, k):
    """k>0 светлее, k<0 темнее"""
    r, g, b, a = c
    if k >= 0:
        return (int(r + (255 - r) * k), int(g + (255 - g) * k), int(b + (255 - b) * k), a)
    k = -k
    return (int(r * (1 - k)), int(g * (1 - k)), int(b * (1 - k)), a)

class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new('RGBA', (w * S, h * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
    def _p(self, pts):
        return [(x * S, y * S) for x, y in pts]
    def ell(self, cx, cy, rx, ry, fill, outline=None, ow=1):
        self.d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=fill, outline=outline, width=int(ow * S) if outline else 0)
    def rect(self, x0, y0, x1, y1, fill, r=0, outline=None, ow=1):
        if r > 0:
            self.d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], radius=r * S, fill=fill, outline=outline, width=int(ow * S) if outline else 0)
        else:
            self.d.rectangle([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill, outline=outline, width=int(ow * S) if outline else 0)
    def poly(self, pts, fill, outline=None):
        self.d.polygon(self._p(pts), fill=fill, outline=outline)
    def line(self, pts, fill, w=1):
        self.d.line(self._p(pts), fill=fill, width=max(1, int(w * S)), joint='curve')
    def arc(self, box, a0, a1, fill, w=1):
        x0, y0, x1, y1 = box
        self.d.arc([x0 * S, y0 * S, x1 * S, y1 * S], a0, a1, fill=fill, width=max(1, int(w * S)))
    def glow(self, cx, cy, r, col):
        g = Image.new('RGBA', self.im.size, (0, 0, 0, 0))
        gd = ImageDraw.Draw(g)
        gd.ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=col)
        g = g.filter(ImageFilter.GaussianBlur(r * S * 0.6))
        self.im = Image.alpha_composite(self.im, g)
        self.d = ImageDraw.Draw(self.im)
    def outline(self, col=(18, 16, 24, 255), px=1.0):
        """тёмный контур вокруг всей фигуры"""
        a = self.im.split()[3]
        big = a.filter(ImageFilter.MaxFilter(int(px * S) * 2 + 1))
        ol = Image.new('RGBA', self.im.size, col)
        ol.putalpha(big)
        self.im = Image.alpha_composite(ol, self.im)
        self.d = ImageDraw.Draw(self.im)
    def done(self):
        im = self.im.resize((self.w * OUT, self.h * OUT), Image.LANCZOS)
        im = fade_edges(im)
        return bake(im) if LIGHT else im

def fade_edges(im, frac=0.08):
    """Свечение не должно обрываться по границе кадра: гасим прозрачность у краёв."""
    import numpy as np
    a = np.asarray(im, dtype=np.float32)
    h, w = a.shape[:2]
    m = max(2, int(min(h, w) * frac))
    ramp = np.ones(w, dtype=np.float32); t = np.linspace(0, 1, m) ** 1.5
    ramp[:m] = t; ramp[-m:] = np.minimum(ramp[-m:], t[::-1])
    rampy = np.ones(h, dtype=np.float32); rampy[:m] = t; rampy[-m:] = np.minimum(rampy[-m:], t[::-1])
    a[..., 3] *= rampy[:, None] * ramp[None, :]
    return Image.fromarray(a.astype(np.uint8))

def bake(im, k=0.9):
    """Запекает объём: из силуэта строится карта высот, по ней считается свет сверху-слева."""
    import numpy as np
    from scipy import ndimage as ndi
    a = np.asarray(im, dtype=np.float32) / 255.0
    m = a[..., 3] > 0.4
    if not m.any():
        return im
    R = 5.0 * OUT
    d = ndi.distance_transform_edt(m)
    h = ndi.gaussian_filter(np.minimum(d, R) / R * R * 0.6, 0.8 * OUT)
    gy, gx = np.gradient(h)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    L = np.array([-0.5, -0.6, 0.62]); L /= np.linalg.norm(L)
    lam = np.clip((n * L).sum(-1), 0, 1)
    f = np.clip(1 + k * (lam - L[2]), 0.62, 1.28)
    out = a.copy()
    out[..., :3] = np.clip(out[..., :3] * f[..., None], 0, 1)
    return Image.fromarray((out * 255).astype(np.uint8))

def sheet(images, cols, pad=4, bg=(40, 48, 44, 255), scale=3):
    w = max(i.width for i in images); h = max(i.height for i in images)
    rows = (len(images) + cols - 1) // cols
    out = Image.new('RGBA', (cols * (w + pad), rows * (h + pad)), bg)
    for n, im in enumerate(images):
        out.alpha_composite(im, ((n % cols) * (w + pad) + (w - im.width) // 2, (n // cols) * (h + pad) + (h - im.height)))
    return out.resize((out.width * scale, out.height * scale), Image.NEAREST)
