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
  { id: 22, name: 'Владыка пепла', level: 80, aggro: 540, spd: 114 }
];
const TOWNS = require('./content').TOWNS;
const WORLD = { w: 12500, h: 4000, spawn: { x: 2000, y: 2000 }, safeR: 220, towns: TOWNS };
const inSafe = p => TOWNS.some(t => Math.hypot(p.x - t.x, p.y - t.y) < t.r);
const nearestTown = p => TOWNS.reduce((a, t) => (Math.hypot(p.x - t.x, p.y - t.y) < Math.hypot(p.x - a.x, p.y - a.y) ? t : a), TOWNS[0]);
const SPAWNS = [];
(function () {
  let s = 12345; const rnd = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
  // первая область: кольца вокруг Деревни Рассвета
  const rings = [[1, 450, 900, 14], [2, 800, 1200, 14], [3, 1100, 1500, 12], [4, 1400, 1750, 10], [5, 1700, 1950, 8]];
  for (const [mob, r0, r1, n] of rings) for (let i = 0; i < n; i++) {
    const a = rnd() * Math.PI * 2, r = r0 + rnd() * (r1 - r0);
    SPAWNS.push({ mob, x: Math.round(2000 + Math.cos(a) * r), y: Math.round(2000 + Math.sin(a) * r) });
  }
  // вторая область: вокруг Грозового Перевала, без западного сектора (там граница с первой областью)
  const rings2 = [[6, 380, 700, 12], [7, 650, 900, 12], [8, 850, 1050, 10], [9, 950, 1150, 8], [10, 1000, 1250, 8]];
  for (const [mob, r0, r1, n] of rings2) for (let i = 0; i < n; i++) {
    const a = (rnd() * 2 - 1) * 1.95, r = r0 + rnd() * (r1 - r0);
    const x = Math.round(4900 + Math.cos(a) * r), y = Math.round(2000 + Math.sin(a) * r);
    if (x < 5990 && y > 20 && y < 3980) SPAWNS.push({ mob, x, y });
  }
  // третья область: вокруг Ледяной Гавани, весь круг (запад не пересекается со второй областью)
  const rings3 = [[11, 380, 700, 12], [12, 650, 900, 12], [13, 850, 1050, 10], [14, 950, 1150, 8], [15, 1000, 1250, 8], [16, 1150, 1400, 6]];
  for (const [mob, r0, r1, n] of rings3) for (let i = 0; i < n; i++) {
    const a = rnd() * Math.PI * 2, r = r0 + rnd() * (r1 - r0);
    const x = Math.round(8000 + Math.cos(a) * r), y = Math.round(2000 + Math.sin(a) * r);
    if (x < 9490 && y > 20 && y < 3980) SPAWNS.push({ mob, x, y });
  }
  // четвёртая область: вокруг Пепельного Предела
  const rings4 = [[17, 380, 700, 12], [18, 650, 900, 12], [19, 850, 1050, 10], [20, 950, 1150, 8], [21, 1000, 1250, 8], [22, 1150, 1400, 6]];
  for (const [mob, r0, r1, n] of rings4) for (let i = 0; i < n; i++) {
    const a = rnd() * Math.PI * 2, r = r0 + rnd() * (r1 - r0);
    const x = Math.round(11000 + Math.cos(a) * r), y = Math.round(2000 + Math.sin(a) * r);
    if (x > 9600 && x < 12490 && y > 20 && y < 3980) SPAWNS.push({ mob, x, y });
  }
  // вокруг замков монстры не живут
  const keep = require('./content').CASTLES;
  for (let i = SPAWNS.length - 1; i >= 0; i--) if (keep.some(c => Math.hypot(SPAWNS[i].x - c.x, SPAWNS[i].y - c.y) < c.r + 220)) SPAWNS.splice(i, 1);
})();
module.exports = { RACES, CLASSES, MOBS, WORLD, SPAWNS, MAX_LEVEL, expFor, statsOf, inSafe, nearestTown };
const B = require('./balance');
for (const m of MOBS) B.fill(m, module.exports);
