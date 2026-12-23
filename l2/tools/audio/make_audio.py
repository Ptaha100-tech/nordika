"""Синтез всех звуков игры (numpy + scipy). Запуск: python3 make_audio.py <папка_вывода>
Эффекты и музыка полностью сделаны здесь, внешних записей нет. Выход: ogg (через ffmpeg)."""
import sys, os, subprocess
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 22050
rng = np.random.default_rng(7)

def t_(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.005, r=0.1, curve=2.0):
    e = np.ones(n); na = max(1, int(SR * a)); nr = max(1, int(SR * r))
    e[:na] = np.linspace(0, 1, na); e[-nr:] = np.minimum(e[-nr:], np.linspace(1, 0, nr) ** curve)
    return e
def decay(n, tau): return np.exp(-np.arange(n) / (SR * tau))
def noise(d): return rng.standard_normal(int(SR * d))
def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, min(hi, SR * 0.49)], 'band', fs=SR, output='sos'), x)
def lp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'high', fs=SR, output='sos'), x)
def sweep(d, f0, f1):
    t = t_(d); f = np.geomspace(f0, f1, len(t)); return np.sin(2 * np.pi * np.cumsum(f) / SR)
def tone(f, d, harm=(1.0, 0.4, 0.2), tau=0.3):
    t = t_(d); y = sum(a * np.sin(2 * np.pi * f * (i + 1) * t) for i, a in enumerate(harm))
    return y * decay(len(t), tau)
def bell(f, d=0.6, tau=0.25):
    t = t_(d); y = sum(a * np.sin(2 * np.pi * f * k * t) for k, a in [(1, 1), (2.76, .5), (5.4, .25), (8.93, .12)])
    return y * decay(len(t), tau)
def norm(x, peak=0.8):
    m = np.max(np.abs(x)); return x / m * peak if m > 0 else x
def mix(*parts, n=None):
    n = n or max(len(p[1]) + int(SR * p[0]) for p in parts)
    out = np.zeros(n)
    for off, p, g in parts:
        o = int(SR * off); out[o:o + len(p)] += p[:max(0, n - o)] * g
    return out

# ---------------------------------------------------------------- эффекты
def swing():
    n = noise(0.22); y = bp(n, 700, 4500) * np.sin(np.linspace(0, np.pi, len(n))) ** 1.5
    return norm(y, .5)
def hit():
    t = t_(0.2); th = np.sin(2 * np.pi * np.cumsum(np.geomspace(190, 55, len(t))) / SR) * decay(len(t), .06)
    cl = hp(noise(0.2), 1800) * decay(len(t), .012)
    return norm(th + cl * .7, .8)
def crit():
    h = hit(); p = bell(1650, .5, .12) * .45
    return norm(mix((0, h, 1), (0.01, p, 1)), .85)
def miss(): return norm(bp(noise(.18), 500, 2600) * np.sin(np.linspace(0, np.pi, int(SR * .18))), .22)
def hurt():
    t = t_(.28); y = np.sin(2 * np.pi * np.cumsum(np.geomspace(150, 70, len(t))) / SR) * decay(len(t), .09)
    y += .4 * signal.sawtooth(2 * np.pi * 95 * t) * decay(len(t), .05)
    return norm(lp(y, 1800), .8)
def magic():
    parts = []
    for i, f in enumerate([660, 880, 1100, 1320]): parts.append((i * .05, bell(f, .45, .15), .5))
    sh = bp(noise(.4), 3000, 9000) * np.sin(np.linspace(0, np.pi, int(SR * .4))) * .12
    return norm(mix(*parts, (0, sh, 1)), .6)
def whirl():
    n = noise(.55); x = bp(n, 400, 3800); m = 1 + .6 * np.sin(2 * np.pi * 11 * t_(.55))
    return norm(x * m * np.sin(np.linspace(0, np.pi, len(x))) ** 1.2, .6)
def skill():
    return norm(mix((0, sweep(.3, 300, 1400) * env(int(SR * .3), .01, .15), .6), (0.05, bell(990, .4, .12), .4)), .6)
def step_soft():
    y = lp(noise(.1), 900) * decay(int(SR * .1), .03); return norm(y, .28)
def step_hard():
    y = bp(noise(.09), 1200, 4200) * decay(int(SR * .09), .012) + lp(noise(.09), 400) * decay(int(SR * .09), .03) * .6
    return norm(y, .3)
def step_snow():
    y = hp(noise(.12), 2500) * decay(int(SR * .12), .035) + lp(noise(.12), 700) * decay(int(SR * .12), .05) * .5
    return norm(y, .26)
def click():
    t = t_(.05); return norm(np.sin(2 * np.pi * 1500 * t) * decay(len(t), .012) + hp(noise(.05), 3000) * decay(len(t), .004) * .3, .3)
def levelup():
    parts = [(i * .12, bell(f, .9, .35), .6) for i, f in enumerate([523, 659, 784, 1047])]
    parts.append((.48, bell(1319, 1.2, .5), .5))
    return norm(mix(*parts), .75)
def potion():
    parts = []
    for i, f in enumerate([420, 520, 470]):
        t = t_(.09); y = np.sin(2 * np.pi * np.cumsum(np.linspace(f, f * 1.5, len(t))) / SR) * env(len(t), .01, .05)
        parts.append((i * .11, y, .5))
    return norm(mix(*parts), .5)
def mob_die():
    t = t_(.45); y = np.sin(2 * np.pi * np.cumsum(np.geomspace(300, 60, len(t))) / SR) * decay(len(t), .18)
    y += lp(noise(.45), 1200) * decay(len(t), .1) * .5
    return norm(y, .7)
def me_die():
    t = t_(1.2); parts = [(0, tone(110, 1.2, (1, .5, .25), .5), .7), (0, tone(130.8, 1.2, (1, .4, .2), .45), .55),
                          (0, lp(noise(1.2), 500) * decay(len(t), .3), .3)]
    return norm(lp(mix(*parts), 1800), .7)
def coin():
    return norm(mix((0, bell(1760, .35, .08), 1), (.08, bell(2349, .45, .12), .8)), .55)
def enchant_ok():
    return norm(mix((0, bell(784, .8, .3), .7), (.1, bell(1175, .9, .35), .7), (.2, bell(1568, 1.0, .4), .6),
                    (0, bp(noise(.8), 4000, 9000) * decay(int(SR * .8), .25) * .15, 1)), .75)
def enchant_fail():
    t = t_(.5); y = (signal.sawtooth(2 * np.pi * 90 * t) + signal.sawtooth(2 * np.pi * 96 * t)) * decay(len(t), .2)
    return norm(lp(y, 900), .6)
def quest():
    return norm(mix((0, bell(659, .6, .25), .7), (.14, bell(880, .8, .3), .7)), .6)

SFX = dict(swing=swing, hit=hit, crit=crit, miss=miss, hurt=hurt, magic=magic, whirl=whirl, skill=skill,
           step_soft=step_soft, step_hard=step_hard, step_snow=step_snow, click=click, levelup=levelup,
           potion=potion, mob_die=mob_die, me_die=me_die, coin=coin, enchant_ok=enchant_ok, enchant_fail=enchant_fail, quest=quest)

# ---------------------------------------------------------------- музыка
def midi(m): return 440.0 * 2 ** ((m - 69) / 12)
def reverb(x, sec=2.2, wet=.35):
    n = int(SR * sec); ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (SR * sec * .28)); ir = lp(ir, 5000)
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(x, ir)[:len(x)]
    return x * (1 - wet) + w * wet
def pad(notes, d, vol=1.0):
    t = t_(d); y = np.zeros(len(t))
    for m in notes:
        f = midi(m)
        for det in (-.004, 0, .004):
            y += np.sin(2 * np.pi * f * (1 + det) * t) + .3 * np.sin(2 * np.pi * 2 * f * (1 + det) * t) * .5
    y /= (len(notes) * 3)
    return y * env(len(t), d * .35, d * .4, 1.0) * vol
def pluck(m, d=1.6, vol=1.0):
    t = t_(d); f = midi(m)
    y = (np.sin(2 * np.pi * f * t) + .35 * np.sin(2 * np.pi * 2 * f * t) + .12 * np.sin(2 * np.pi * 3 * f * t)) * decay(len(t), .55)
    return y * env(len(t), .004, .1) * vol

def track(prog, scale, root, seed, bars_len=10.0, ambience=None, melody_density=.55, bass=True):
    r = np.random.default_rng(seed)
    total = bars_len * len(prog); tail = 3.0
    n = int(SR * (total + tail)); out = np.zeros(n)
    for i, chord in enumerate(prog):
        off = int(SR * i * bars_len)
        p = pad([root + c for c in chord], bars_len + 2.0)
        out[off:off + len(p)] += p[:n - off] * .55
        if bass:
            b = pad([root + chord[0] - 12], bars_len + 1.0, .9)
            out[off:off + len(b)] += b[:n - off] * .45
        step = bars_len / 8.0
        for k in range(8):
            if r.random() < melody_density:
                deg = scale[r.integers(0, len(scale))] + 12 * r.integers(0, 2)
                note = root + deg + 12
                pl = pluck(note, 2.0, .35 * (.6 + .4 * r.random()))
                o = int(SR * (i * bars_len + k * step + r.random() * .08))
                out[o:o + len(pl)] += pl[:n - o]
    if ambience is not None:
        out += ambience(n) 
    out = reverb(out, 2.6, .4)
    loop = out[:int(SR * total)].copy(); wrap = out[int(SR * total):int(SR * total) + int(SR * tail)]
    loop[:len(wrap)] += wrap
    # короткое согласование стыка
    f = int(SR * .05); loop[:f] *= np.linspace(0, 1, f); loop[-f:] *= np.linspace(1, 0, f)
    return norm(loop, .6)

def amb_wind(n):
    x = bp(rng.standard_normal(n), 200, 900); m = .5 + .5 * np.sin(2 * np.pi * np.arange(n) / SR / 13.0)
    return lp(x, 700) * m * .06
def amb_fire(n):
    x = lp(rng.standard_normal(n), 500) * .02
    for _ in range(int(n / SR * 9)):
        o = rng.integers(0, n - 800); k = int(rng.integers(100, 500)); x[o:o + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / 80) * .05
    return x
def amb_ice(n):
    t = np.arange(n) / SR; y = np.zeros(n)
    for f, ph in [(2093, 0), (2637, 1.7), (3136, 3.1)]:
        y += np.sin(2 * np.pi * f * t + ph) * (.5 + .5 * np.sin(2 * np.pi * t / 7 + ph))
    return y * .008
def amb_birds(n):
    x = np.zeros(n)
    for _ in range(int(n / SR * .6)):
        o = rng.integers(0, n - SR); f0 = rng.uniform(2200, 3600); d = rng.uniform(.08, .16)
        for j in range(int(rng.integers(2, 5))):
            s = sweep(d, f0, f0 * rng.uniform(.8, 1.3)) * env(int(SR * d), .01, .04)
            p = o + int(j * SR * (d + .05)); x[p:p + len(s)] += s * .03
    return x

MUSIC = {
    "zone0": dict(prog=[[0, 4, 7], [9, 12, 16], [5, 9, 12], [7, 11, 14]], scale=[0, 2, 4, 7, 9], root=48, seed=1, amb=amb_birds),
    "zone1": dict(prog=[[2, 5, 9], [0, 4, 7], [7, 10, 14], [2, 5, 9]], scale=[0, 2, 3, 5, 7, 9], root=50, seed=2, amb=amb_wind),
    "zone2": dict(prog=[[9, 12, 16], [5, 9, 12], [0, 4, 7], [4, 7, 11]], scale=[0, 3, 5, 7, 10], root=45, seed=3, amb=amb_ice),
    "zone3": dict(prog=[[4, 7, 11], [5, 9, 12], [4, 7, 11], [2, 5, 9]], scale=[0, 1, 4, 5, 7, 8], root=40, seed=4, amb=amb_fire),
}

def save(name, x, outdir, q):
    wav = os.path.join('/tmp', 'audio_' + name + '.wav')
    wavfile.write(wav, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, '-c:a', 'libvorbis', '-q:a', str(q), os.path.join(outdir, name + '.ogg')], check=True)
    os.remove(wav)

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'out'
    os.makedirs(out, exist_ok=True)
    only = sys.argv[2] if len(sys.argv) > 2 else ''
    for k, f in SFX.items():
        if only in ('', 'sfx'): save(k, f(), out, 4)
    for k, m in MUSIC.items():
        if only in ('', 'music'): save(k, track(m['prog'], m['scale'], m['root'], m['seed'], ambience=m['amb']), out, 1)
    print('готово')
