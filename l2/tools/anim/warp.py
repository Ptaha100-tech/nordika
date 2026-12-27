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
    arm = ss(rig.u, 0.58, 0.66) * ss(rig.v, 0.0, 0.12) * (1 - ss(rig.v, 0.55, 0.7))
    for i in range(n):
        t = i / (n - 1)
        # замах назад -> удар вперёд -> возврат
        if t < 0.35: a = -0.5 * (t / 0.35)
        elif t < 0.55: a = -0.5 + 1.4 * ((t - 0.35) / 0.2)
        else: a = 0.9 * (1 - (t - 0.55) / 0.45)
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

# ---------- дополнительные типы ----------
def lean_field(rig, ang, hip_v=0.9, top_v=0.25):
    x0, x1, y0, y1 = rig.b
    pivot = ((x0 + x1) / 2, y0 + (y1 - y0) * hip_v)
    w = ss(rig.v, hip_v, top_v)
    return rot_field(rig, w, pivot, ang)

def brute_attack(rig, n=5):
    out = []
    x0, x1, y0, y1 = rig.b
    pivot = (x0 + (x1 - x0) * 0.68, y0 + (y1 - y0) * 0.3)
    arm = ss(rig.u, 0.5, 0.7) * ss(rig.v, 0.08, 0.25) * (1 - ss(rig.v, 0.65, 0.85))
    for i in range(n):
        t = i / (n - 1)
        if t < 0.4: k = t / 0.4; a, ln, dip = -1.0 * k, -0.18 * k, -2 * k
        elif t < 0.6: k = (t - 0.4) / 0.2; a, ln, dip = -1.0 + 2.2 * k, -0.18 + 0.5 * k, -2 + 7 * k
        else: k = (t - 0.6) / 0.4; a, ln, dip = 1.2 * (1 - k), 0.32 * (1 - k), 5 * (1 - k)
        dx1, dy1 = rot_field(rig, arm, pivot, a)
        dx2, dy2 = lean_field(rig, ln)
        out.append(rig.render(dx1 + dx2 + ln * 14, dy1 + dy2 + dip))
    return out

def caster_attack(rig, n=5):
    out = []
    x0, x1, y0, y1 = rig.b
    pivot = (x0 + (x1 - x0) * 0.65, y0 + (y1 - y0) * 0.35)
    arm = ss(rig.u, 0.5, 0.7) * ss(rig.v, 0.0, 0.2) * (1 - ss(rig.v, 0.6, 0.8))
    for i in range(n):
        t = i / (n - 1)
        if t < 0.45: k = t / 0.45; a, up, ln = -0.5 * k, -6 * k, -0.08 * k
        elif t < 0.65: k = (t - 0.45) / 0.2; a, up, ln = -0.5 + 1.1 * k, -6 + 4 * k, -0.08 + 0.22 * k
        else: k = (t - 0.65) / 0.35; a, up, ln = 0.6 * (1 - k), -2 * (1 - k), 0.14 * (1 - k)
        dx1, dy1 = rot_field(rig, arm, pivot, a)
        dx2, dy2 = lean_field(rig, ln)
        out.append(rig.render(dx1 + dx2, dy1 + dy2 + up))
    return out

def archer_attack(rig, n=5):
    out = []
    for i in range(n):
        t = i / (n - 1)
        if t < 0.5: k = t / 0.5; ln, sh = -0.07 * k, -3 * k          # натяжка
        elif t < 0.65: k = (t - 0.5) / 0.15; ln, sh = -0.07 + 0.2 * k, -3 + 8 * k   # выстрел и отдача
        else: k = (t - 0.65) / 0.35; ln, sh = 0.13 * (1 - k), 5 * (1 - k)
        dx, dy = lean_field(rig, ln)
        out.append(rig.render(dx + sh, dy))
    return out

def blob_walk(rig, n=6):
    out = []
    x0, x1, y0, y1 = rig.b
    cx, by = (x0 + x1) / 2, y1
    for i in range(n):
        ph = 2 * np.pi * i / n
        sq = 0.07 * np.sin(2 * ph)
        sx = 1 - sq; sy = 1 + sq
        dx = (rig.X - cx) * (1 / sx - 1) + np.sin(ph) * 2 * (1 - rig.v)
        dy = (rig.Y - by) * (1 / sy - 1) - abs(np.sin(ph)) * 3
        out.append(rig.render(dx, dy))
    return out

def blob_attack(rig, n=5):
    out = []
    x0, x1, y0, y1 = rig.b
    cx, by = (x0 + x1) / 2, y1
    for i in range(n):
        t = i / (n - 1)
        if t < 0.4: k = t / 0.4; s, l = 0.14 * k, -6 * k
        elif t < 0.6: k = (t - 0.4) / 0.2; s, l = 0.14 - 0.3 * k, -6 + 20 * k
        else: k = (t - 0.6) / 0.4; s, l = -0.16 * (1 - k), 14 * (1 - k)
        sx = 1 - s * 0.7; sy = 1 + s
        dx = (rig.X - cx) * (1 / sx - 1) + l
        dy = (rig.Y - by) * (1 / sy - 1)
        out.append(rig.render(dx, dy))
    return out

def flipped(fn, path, n):
    rig = Rig(path)
    rig.src = rig.src[:, ::-1].copy()
    rig.b = (rig.w - 1 - rig.b[1], rig.w - 1 - rig.b[0], rig.b[2], rig.b[3])
    rig.u = (rig.X - rig.b[0]) / max(1, rig.b[1] - rig.b[0])
    return [f[:, ::-1].copy() for f in fn(rig, n)]
