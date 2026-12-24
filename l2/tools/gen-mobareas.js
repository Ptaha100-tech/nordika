// Печатает таблицу мест обитания монстров для клиента (MOB_AREAS в world.gd).
// Запуск: node tools/gen-mobareas.js  — после изменения мест появления монстров в src/data.js.
const D = require('../src/data');
const g = {}; D.SPAWNS.forEach(s => { (g[s.mob] = g[s.mob] || []).push(s); });
const rows = D.MOBS.map(m => {
  const a = g[m.id] || []; if (!a.length) return null;
  const xs = a.map(s => s.x), ys = a.map(s => s.y);
  const cx = Math.round(xs.reduce((p, c) => p + c) / a.length), cy = Math.round(ys.reduce((p, c) => p + c) / a.length);
  const rx = Math.round((Math.max(...xs) - Math.min(...xs)) / 2 * 0.6), ry = Math.round((Math.max(...ys) - Math.min(...ys)) / 2 * 0.6);
  return `[${m.id}, "${m.name}", ${m.level}, ${cx}, ${cy}, ${rx}, ${ry}]`;
}).filter(Boolean);
console.log('const MOB_AREAS := [' + rows.join(', ') + ']');
