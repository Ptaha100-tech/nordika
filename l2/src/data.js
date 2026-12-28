'use strict';
/* Игровые данные в духе Interlude: расы, профессии, формулы, монстры. Всё придумано для этого проекта. */
const RACES = [
  { id: 0, name: 'Человек', hp: 1.0, mp: 1.0, spd: 120 },
  { id: 1, name: 'Эльф', hp: 0.9, mp: 1.15, spd: 122 },
  { id: 2, name: 'Тёмный эльф', hp: 0.95, mp: 1.1, spd: 122 },
  { id: 3, name: 'Орк', hp: 1.15, mp: 0.9, spd: 117 },
  { id: 4, name: 'Гном', hp: 1.1, mp: 0.95, spd: 115 }
];
const CLASSES = [
  { id: 0, name: 'Воин', hp: 80, mp: 30, hpL: 24, mpL: 6, patk: 6.0, pdef: 8, matk: 2, mdef: 6, atkSpd: 300, range: 40 },
  { id: 1, name: 'Маг', hp: 65, mp: 70, hpL: 18, mpL: 14, patk: 2.5, pdef: 5, matk: 9, mdef: 10, atkSpd: 280, range: 300 }
];
const MAX_LEVEL = 80;
const expFor = L => Math.floor(30 * Math.pow(L - 1, 2.6) + (L - 1) * 25);
function statsOf(race, cls, level) {
  const r = RACES[race] || RACES[0], c = CLASSES[cls] || CLASSES[0], k = level - 1;
  return { maxHp: Math.floor((c.hp + c.hpL * k) * r.hp), maxMp: Math.floor((c.mp + c.mpL * k) * r.mp),
    patk: Math.floor(c.patk * (1 + k * 0.12) * 10) / 10, pdef: Math.floor(c.pdef * (1 + k * 0.1) * 10) / 10,
    matk: Math.floor(c.matk * (1 + k * 0.12) * 10) / 10, mdef: Math.floor(c.mdef * (1 + k * 0.1) * 10) / 10,
    atkSpd: c.atkSpd, range: c.range, speed: r.spd };
}
const MOBS = [
  { id: 1, name: 'Лесной волк', level: 1, aggro: 0, spd: 100 },
  { id: 2, name: 'Болотная крыса', level: 3, aggro: 0, spd: 100 },
  { id: 3, name: 'Костяной стрелок', level: 6, aggro: 250, spd: 105 },
  { id: 4, name: 'Каменный гоблин', level: 10, aggro: 250, spd: 108 },
  { id: 5, name: 'Пещерный тролль', level: 15, aggro: 300, spd: 110 },
  { id: 6, name: 'Ледяной волк', level: 20, aggro: 300, spd: 112 },
  { id: 7, name: 'Горный огр', level: 24, aggro: 300, spd: 108 },
  { id: 8, name: 'Грозовой элементаль', level: 28, aggro: 320, spd: 112 },
  { id: 9, name: 'Тёмный маг', level: 32, aggro: 350, spd: 110 },
  { id: 10, name: 'Ледяной великан', level: 36, aggro: 350, spd: 110 },
  { id: 11, name: 'Снежный йети', level: 40, aggro: 380, spd: 112 },
  { id: 12, name: 'Костяной рыцарь', level: 44, aggro: 380, spd: 110 },
  { id: 13, name: 'Ледяной змей', level: 48, aggro: 400, spd: 116 },
  { id: 14, name: 'Проклятый палач', level: 52, aggro: 420, spd: 112 },
  { id: 15, name: 'Хранитель льдов', level: 56, aggro: 440, spd: 110 },
  { id: 16, name: 'Королевский страж', level: 60, aggro: 460, spd: 114 },
  { id: 17, name: 'Пепельный гончий', level: 62, aggro: 470, spd: 118 },
  { id: 18, name: 'Лавовый голем', level: 66, aggro: 470, spd: 108 },
  { id: 19, name: 'Огненный элементаль', level: 70, aggro: 490, spd: 116 },
  { id: 20, name: 'Демон-страж', level: 74, aggro: 500, spd: 114 },
  { id: 21, name: 'Хранитель вулкана', level: 78, aggro: 520, spd: 112 },
  { id: 22, name: 'Владыка пепла', level: 80, aggro: 540, spd: 114 },
  // рейд-боссы: много здоровья, редкая добыча, возрождаются через 20–40 минут
  { id: 23, name: 'Вожак Серой Стаи', level: 19, aggro: 380, spd: 118, boss: 1, hpMul: 14, atkMul: 1.7, expMul: 10 },
  { id: 24, name: 'Громовой Тиран', level: 38, aggro: 450, spd: 112, boss: 1, hpMul: 16, atkMul: 1.7, expMul: 10 },
  { id: 25, name: 'Король Вечной Зимы', level: 60, aggro: 500, spd: 112, boss: 1, hpMul: 18, atkMul: 1.8, expMul: 10 },
  { id: 26, name: 'Владыка Преисподней', level: 80, aggro: 560, spd: 116, boss: 1, hpMul: 20, atkMul: 1.8, expMul: 10 },
  { id: 27, name: 'Безумный Шаман', level: 28, aggro: 420, spd: 110, boss: 1, hpMul: 15, atkMul: 1.7, expMul: 10 },
  { id: 29, name: 'Хранитель Забытой Обители', level: 55, aggro: 380, spd: 112, boss: 1, dun: 1, hpMul: 12, atkMul: 1.5, expMul: 6 },
  { id: 28, name: 'Ледяной Колосс', level: 50, aggro: 480, spd: 114, boss: 1, hpMul: 17, atkMul: 1.8, expMul: 10 }
];
const TOWNS = require('./content').TOWNS;
// карта: один большой материк (см. content.js): города, дороги, места охоты, подземелье в северо-восточном «кармане»
const C0 = require('./content');
const WORLD = { w: C0.WORLD_W, h: C0.WORLD_H, spawn: { x: TOWNS[0].x, y: TOWNS[0].y }, safeR: C0.TOWN_R, towns: TOWNS };
const inSafe = p => TOWNS.some(t => Math.hypot(p.x - t.x, p.y - t.y) < t.r);
const nearestTown = p => TOWNS.reduce((a, t) => (Math.hypot(p.x - t.x, p.y - t.y) < Math.hypot(p.x - a.x, p.y - a.y) ? t : a), TOWNS[0]);
const SPAWNS = [];
(function () {
  let s = 12345; const rnd = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
  const C = C0, DG = C.DUNGEON;
  const bad = (x, y) => x < 60 || y < 60 || x > WORLD.w - 60 || y > WORLD.h - 60
    || (y < 620 && C.DUNGEONS.some(d => x > d.x1 - 150 && x < d.x2 + 150))
    || TOWNS.some(t => Math.hypot(x - t.x, y - t.y) < t.r + 260)
    || C.CASTLES.some(c => Math.hypot(x - c.x, y - c.y) < c.r + 220);
  const put = (mob, x, y, g) => { x = Math.round(x); y = Math.round(y); if (bad(x, y)) return false; SPAWNS.push(g ? { mob, x, y, g } : { mob, x, y }); return true; };
  /** кольца вокруг центра: уровень растёт с удалением от города, тип зверя берётся по уровню */
  const ringsAround = (cx, cy, lo, hi, n, rMin, rMax, g, mobs) => {
    const types = mobs || (() => { const l = []; for (const m of C.MOB_LVLS) if (m[1] >= lo - 3 && m[1] <= hi + 1) l.push(m[0]); return l.length ? l : [C.mobAt(lo)[0]]; })();
    for (let i = 0, tries = 0; i < n && tries++ < n * 20;) {
      const k = rnd(), r = rMin + k * (rMax - rMin), a = rnd() * Math.PI * 2;
      const mob = types[Math.min(types.length - 1, Math.floor(k * types.length))];
      if (put(mob, cx + Math.cos(a) * r, cy + Math.sin(a) * r, g)) i++;
    }
  };
  for (const t of TOWNS) {
    const [lo, hi] = t.band, start = t.start !== undefined;
    // у стартовых городов первые пять видов зверей (кольцами), у остальных — звери по уровню города
    ringsAround(t.x, t.y, lo, hi, start ? 70 : 90, 620, start ? 2900 : 3100, 't' + t.id, start ? [1, 2, 3, 4, 5] : null);
  }
  for (const sp of C0.SPOTS) {
    ringsAround(sp.x, sp.y, sp.band[0], sp.band[1], 40, 120, 900, 's' + sp.id);
    if (sp.boss) SPAWNS.push({ mob: sp.boss, x: sp.x, y: sp.y - 40, g: 's' + sp.id });
  }
  // вдоль дорог: звери идут от уровня одного города к уровню другого
  const T = id => TOWNS.find(t => t.id === id), mid = t => (t.band[0] + t.band[1]) / 2;
  for (const [a, b] of C0.ROADS) {
    const A = T(a), B = T(b), len = Math.hypot(B.x - A.x, B.y - A.y);
    for (let d = 1800; d < len - 1800; d += 430) {
      const f = d / len, L = mid(A) * (1 - f) + mid(B) * f, q = C0.roadPoint(a, b, f), j = (rnd() - 0.5) * 520, k = (rnd() - 0.5) * 520;
      put(C.mobAt(L)[0], q.x + j, q.y + k);
    }
  }
})();
// подземелья: стража по залам, Хранитель в дальнем конце (чем выше ступень, тем больше стражей)
(function () {
  for (const d of C0.DUNGEONS) {
    const n = 8 + d.tier * 2;
    for (let i = 0; i < n; i++) SPAWNS.push({ mob: d.mobs[i % d.mobs.length], x: d.x1 + 380 + (i % 8) * 95 + (i >> 1) * 4, y: 80 + Math.floor(i / 8) * 130 + (i % 2) * 40, g: 'd' + d.id });
    SPAWNS.push({ mob: d.boss, x: d.x1 + 1300, y: 250, g: 'd' + d.id, name: d.bossName });
  }
})();
module.exports = { RACES, CLASSES, MOBS, WORLD, SPAWNS, MAX_LEVEL, expFor, statsOf, inSafe, nearestTown };
const B = require('./balance');
for (const m of MOBS) {
  B.fill(m, module.exports);
  if (m.boss) { m.hp = Math.round(m.hp * m.hpMul / 5) * 5; m.atk = Math.round(m.atk * m.atkMul); m.def = Math.round(m.def * 1.1); m.exp = Math.round(m.exp * m.expMul); }
}
