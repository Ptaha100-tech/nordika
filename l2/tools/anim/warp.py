"""Оживление готовых рисунков без перерисовки: плавный изгиб по областям (ноги, рука с оружием, голова)."""
import numpy as np, cv2
from PIL import Image

def bbox(a):
    ys, xs = np.where(a[:, :, 3] > 20)
    return xs.min(), xs.max(), ys.min(), ys.max()

def ss(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

class Rig:
    def __init__(self, path, pad=24):
        im = Image.open(path).convert('RGBA')
        self.src = np.array(im)
        h, w = self.src.shape[:2]
        self.h, self.w = h, w
        x0, x1, y0, y1 = bbox(self.src)
        self.b = (x0, x1, y0, y1)
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        self.X, self.Y = xx, yy
        self.u = (xx - x0) / max(1, x1 - x0)   # 0..1 по ширине фигуры
        self.v = (yy - y0) / max(1, y1 - y0)   # 0..1 по высоте (0 — макушка)

    def render(self, dx, dy):
        mx = (self.X - dx).astype(np.float32); my = (self.Y - dy).astype(np.float32)
        return cv2.remap(self.src, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))

def rot_field(rig, wgt, pivot, ang):
    px, py = pivot
    x = rig.X - px; y = rig.Y - py
    c, s = np.cos(ang * wgt), np.sin(ang * wgt)
    nx = c * x + s * y; ny = -s * x + c * y   # обратное отображение
    return (nx - x), (ny - y)

# ---------- человек ----------
def humanoid_walk(rig, n=8, hold_right=True):
    out = []
    for i in range(n):
        ph = 2 * np.pi * i / n
        dx = np.zeros_like(rig.X); dy = np.zeros_like(rig.X)
        leg = ss(rig.v, 0.60, 0.80)
        side = np.tanh((rig.u - 0.5) * 8)
        swing = np.sin(ph) * side
        dx += leg * swing * 7.0 * (rig.v - 0.55)
        lift = np.maximum(0, np.cos(ph) * side)
        dy += -leg * lift * 5.0
        bob = abs(np.sin(ph)) * 2.2
        dy += -bob * (1 - leg * 0.6)
        dx += np.sin(ph) * 0.9 * (1 - rig.v)
        out.append(rig.render(-dx, -dy))
    return out

def humanoid_attack(rig, n=7):
    out = []
    x0, x1, y0, y1 = rig.b
    pivot = (x0 + (x1 - x0) * 0.62, y0 + (y1 - y0) * 0.32)
    arm = ss(rig.u, 0.50, 0.68) * ss(rig.v, 0.10, 0.28) * (1 - ss(rig.v, 0.62, 0.8))
    for i in range(n):
        t = i / (n - 1)
        # замах назад -> удар вперёд -> возврат
        if t < 0.35: a = -0.9 * (t / 0.35)
        elif t < 0.55: a = -0.9 + 2.4 * ((t - 0.35) / 0.2)
        else: a = 1.5 * (1 - (t - 0.55) / 0.45)
        lunge = np.sin(np.clip((t - 0.3) / 0.35, 0, 1) * np.pi) * 7
        dx, dy = rot_field(rig, arm, pivot, a)
        body = ss(rig.v, 1.0, 0.2)
        dx = dx + lunge * body - (0 if t > 0.3 else 3 * (t / 0.3)) * body
        dy = dy + 0
        out.append(rig.render(-dx * -1 if False else dx, dy))
    return out

# ---------- зверь (морда справа) ----------
def beast_walk(rig, n=8):
    out = []
    for i in range(n):
        ph = 2 * np.pi * i / n
        dx = np.zeros_like(rig.X); dy = np.zeros_like(rig.X)
        leg = ss(rig.v, 0.62, 0.85)
        for k, sgn in enumerate((0.15, 0.4, 0.65, 0.88)):
            wl = leg * np.exp(-((rig.u - sgn) ** 2) / 0.012)
            p = ph + k * np.pi / 2
            dx += wl * np.sin(p) * 8 * (rig.v - 0.55)
            dy += -wl * max(0, np.cos(p)) * 5
        dy += -abs(np.sin(ph)) * 2.5
        dy += np.sin(ph * 1 + np.pi / 2) * 1.5 * ss(rig.u, 0.6, 1.0)
        out.append(rig.render(-dx, -dy))
    return out

def beast_bite(rig, n=7):
    out = []
    x0, x1, y0, y1 = rig.b
    pivot = (x0 + (x1 - x0) * 0.35, y0 + (y1 - y0) * 0.55)
    head = ss(rig.u, 0.55, 0.8) * ss(rig.v, 0.05, 0.3) * (1 - ss(rig.v, 0.75, 0.95))
    for i in range(n):
        t = i / (n - 1)
        if t < 0.3: a, l = -0.35 * (t / 0.3), -9 * (t / 0.3)
        elif t < 0.5: k = (t - 0.3) / 0.2; a, l = -0.35 + 0.7 * k, -9 + 30 * k
        else: k = (t - 0.5) / 0.5; a, l = 0.35 * (1 - k), 21 * (1 - k)
        dx, dy = rot_field(rig, head, pivot, a)
        body = ss(rig.u, 0.1, 0.9)
        dx = dx + l * (0.35 + 0.65 * body)
        dy = dy + (-abs(l) * 0.12)
        out.append(rig.render(-dx * -1 if False else dx, dy))
    return out

def sheet(rows, cell=None, bg=(52, 66, 46, 255)):
    h, w = rows[0][0].shape[:2]
    S = Image.new('RGBA', (w * max(len(r) for r in rows), h * len(rows)), bg)
    for j, r in enumerate(rows):
        for i, f in enumerate(r):
            S.alpha_composite(Image.fromarray(f), (i * w, j * h))
    return S
