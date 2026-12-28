import os, sys
from warp import *
A = '/home/claude/nordika/l2/client/art/units/'
O = '/home/claude/nordika/l2/client/art/anim/'
os.makedirs(O, exist_ok=True)
KIND = {}
for r in range(5):
    KIND['c_%d_0' % r] = 'human'; KIND['c_%d_1' % r] = 'caster'
for m in (1, 2, 6, 17): KIND['m_%d' % m] = 'beast'
for m in (8, 13, 15, 21, 28): KIND['m_%d' % m] = 'blob'
KIND['m_3'] = 'archer'
for m in (9, 22, 27, 29): KIND['m_%d' % m] = 'caster'
for m in (4, 12, 14, 16, 20, 24, 25): KIND['m_%d' % m] = 'human'
for m in (5, 7, 10, 11, 18, 19, 23, 26): KIND['m_%d' % m] = 'brute'
for m in ('m_d1','m_d3','m_d5','m_d7'): KIND[m] = 'brute'
for m in ('m_d2',): KIND[m] = 'caster'
for m in ('m_d4','m_d6'): KIND[m] = 'human'
WALK, ATT = 6, 5
def frames(name, kind):
    p = A + name + '.png'
    if kind == 'beast':
        return flipped(beast_walk, p, WALK) + flipped(beast_bite, p, ATT)
    rig = Rig(p)
    if kind in ('human', 'caster', 'archer', 'brute'):
        walk = humanoid_walk(rig, WALK)
    else:
        walk = blob_walk(rig, WALK)
    att = {'human': humanoid_attack, 'caster': caster_attack, 'archer': archer_attack, 'brute': brute_attack, 'blob': blob_attack}[kind](rig, ATT)
    return walk + att
if __name__ == '__main__':
    only = sys.argv[1:]
    for name, kind in KIND.items():
        if only and name not in only: continue
        fr = frames(name, kind)
        h, w = fr[0].shape[:2]
        S = Image.new('RGBA', (w * 4, h * 3), (0, 0, 0, 0))
        for i, f in enumerate(fr):
            S.alpha_composite(Image.fromarray(f), ((i % 4) * w, (i // 4) * h))
        S.save(O + 'a_' + name + '.png', optimize=True)
    print('done', len(KIND))
