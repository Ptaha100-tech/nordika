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
  { id: 0, name: 'Воин', hp: 80, mp: 30, hpL: 24, mpL: 6, patk: 4.0, pdef: 8, matk: 2, mdef: 6, atkSpd: 300, range: 40 },
  { id: 1, name: 'Маг', hp: 55, mp: 70, hpL: 15, mpL: 14, patk: 2.5, pdef: 5, matk: 9, mdef: 10, atkSpd: 280, range: 300 }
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
  { id: 1, name: 'Лесной волк', level: 1, hp: 60, atk: 6, def: 4, exp: 40, aggro: 0, spd: 100 },
  { id: 2, name: 'Болотная крыса', level: 3, hp: 130, atk: 11, def: 8, exp: 90, aggro: 0, spd: 100 },
  { id: 3, name: 'Костяной стрелок', level: 6, hp: 320, atk: 24, def: 16, exp: 260, aggro: 250, spd: 105 },
  { id: 4, name: 'Каменный гоблин', level: 10, hp: 700, atk: 45, def: 30, exp: 700, aggro: 250, spd: 108 },
  { id: 5, name: 'Пещерный тролль', level: 15, hp: 1700, atk: 90, def: 60, exp: 2000, aggro: 300, spd: 110 }
];
const WORLD = { w: 4000, h: 4000, spawn: { x: 2000, y: 2000 }, safeR: 220 };
const SPAWNS = [];
(function () {
  let s = 12345; const rnd = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
  const rings = [[1, 450, 900, 14], [2, 800, 1200, 14], [3, 1100, 1500, 12], [4, 1400, 1750, 10], [5, 1700, 1950, 8]];
  for (const [mob, r0, r1, n] of rings) for (let i = 0; i < n; i++) {
    const a = rnd() * Math.PI * 2, r = r0 + rnd() * (r1 - r0);
    SPAWNS.push({ mob, x: Math.round(WORLD.spawn.x + Math.cos(a) * r), y: Math.round(WORLD.spawn.y + Math.sin(a) * r) });
  }
})();
module.exports = { RACES, CLASSES, MOBS, WORLD, SPAWNS, MAX_LEVEL, expFor, statsOf };
