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
// карта: север — общие города и подземелье, юг — стартовые города рас
const WORLD = { w: 12500, h: 8400, spawn: { x: 2000, y: 2000 }, safeR: require('./content').TOWN_R, towns: TOWNS };
const inSafe = p => TOWNS.some(t => Math.hypot(p.x - t.x, p.y - t.y) < t.r);
const nearestTown = p => TOWNS.reduce((a, t) => (Math.hypot(p.x - t.x, p.y - t.y) < Math.hypot(p.x - a.x, p.y - a.y) ? t : a), TOWNS[0]);
const SPAWNS = [];
(function () {
  let s = 12345; const rnd = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
  const C = require('./content'), DG = C.DUNGEON;
  const SH = C.TOWN_R - 220;   // кольца монстров сдвинуты наружу: город стал больше
  const bad = (x, y) => x < 40 || y < 40 || x > WORLD.w - 40 || y > WORLD.h - 40
    || (x > DG.x1 - 150 && x < DG.x2 + 150 && y < DG.y2 + 150)
    || C.CASTLES.some(c => Math.hypot(x - c.x, y - c.y) < c.r + 220);
  /** кольцами вокруг города: [монстр, радиус от, радиус до, сколько]; ok(x, y, угол) отсекает лишнее */
  const area = (cx, cy, rings, ok) => {
    for (const [mob, r0, r1, n] of rings) for (let made = 0, tries = 0; made < n && tries++ < n * 15;) {
      const a = rnd() * Math.PI * 2, r = r0 + SH + rnd() * (r1 - r0);
      const x = Math.round(cx + Math.cos(a) * r), y = Math.round(cy + Math.sin(a) * r);
      if (bad(x, y) || (ok && !ok(x, y, a))) continue;
      SPAWNS.push({ mob, x, y }); made++;
    }
  };
  const T = id => TOWNS.find(t => t.id === id);
  // первая область: кольца вокруг Деревни Рассвета
  area(T(1).x, T(1).y, [[1, 450, 900, 15], [2, 800, 1200, 15], [3, 1100, 1500, 13], [4, 1400, 1750, 11], [5, 1700, 1950, 9]]);
  // вторая область: вокруг Грозового Перевала, без западного сектора (там граница с первой областью)
  area(T(2).x, T(2).y, [[6, 380, 700, 12], [7, 650, 900, 12], [8, 850, 1050, 10], [9, 950, 1150, 8], [10, 1000, 1250, 8]], (x, y, a) => Math.cos(a) > -0.37 && x < 6300);
  // третья область: вокруг Ледяной Гавани
  area(T(3).x, T(3).y, [[11, 380, 700, 12], [12, 650, 900, 12], [13, 850, 1050, 10], [14, 950, 1150, 8], [15, 1000, 1250, 8], [16, 1150, 1400, 6]], x => x < 9490);
  // четвёртая область: вокруг Пепельного Предела
  area(T(4).x, T(4).y, [[17, 380, 700, 12], [18, 650, 900, 12], [19, 850, 1050, 10], [20, 950, 1150, 8], [21, 1000, 1250, 8], [22, 1150, 1400, 6]], x => x > 9600);
  // у каждого стартового города рас свои земли для первых уровней: те же звери, что у Деревни Рассвета
  for (const id of [5, 6, 7, 8]) area(T(id).x, T(id).y, [[1, 450, 850, 14], [2, 800, 1150, 14], [3, 1050, 1450, 12], [4, 1350, 1700, 10], [5, 1600, 1900, 8]]);
})();
// места рейд-боссов: далеко от городов, у границы своей области
SPAWNS.push({ mob: 23, x: 600, y: 2700 }, { mob: 27, x: 5400, y: 650 }, { mob: 24, x: 5700, y: 3200 },
  { mob: 28, x: 7300, y: 3250 }, { mob: 25, x: 8800, y: 900 }, { mob: 26, x: 11800, y: 3050 });
// подземелье: рыцари и палачи по залам, Хранитель в дальнем конце
(function () {
  const Dn = require('./content').DUNGEON;
  for (let i = 0; i < 10; i++) SPAWNS.push({ mob: 12, x: 6620 + (i % 5) * 65, y: 90 + Math.floor(i / 5) * 170 + (i % 2) * 60 });
  for (let i = 0; i < 8; i++) SPAWNS.push({ mob: 14, x: 6900 + (i % 4) * 60, y: 100 + Math.floor(i / 4) * 200 + (i % 2) * 40 });
  SPAWNS.push({ mob: 29, x: 7400, y: 250 });
})();
module.exports = { RACES, CLASSES, MOBS, WORLD, SPAWNS, MAX_LEVEL, expFor, statsOf, inSafe, nearestTown };
const B = require('./balance');
for (const m of MOBS) {
  B.fill(m, module.exports);
  if (m.boss) { m.hp = Math.round(m.hp * m.hpMul / 5) * 5; m.atk = Math.round(m.atk * m.atkMul); m.def = Math.round(m.def * 1.1); m.exp = Math.round(m.exp * m.expMul); }
}
