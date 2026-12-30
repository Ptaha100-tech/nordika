// Переносит данные мира с сервера в клиент: города с планировкой, места монстров, жители.
// Запуск: node tools/gen-world.js  — после любого изменения городов, жителей или мест монстров в src/.
const fs = require('fs'), path = require('path');
process.env.DATA_DIR = process.env.DATA_DIR || fs.mkdtempSync('/tmp/l2gen');
const D = require('../src/data'), X = require('../src/content');
const v2 = p => `Vector2(${p.x}, ${p.y})`;
const towns = X.TOWNS.map(t => {
  const L = X.LAYOUT[t.id];
  const hs = a => '[' + a.map(h => `Vector3(${h.x}, ${h.y}, ${h.v})`).join(', ') + ']';
  return `{"id": ${t.id}, "name": "${t.name}", "p": Vector2(${t.x}, ${t.y}), "r": ${t.r}.0, "lv": "${t.lv}", "style": ${t.style}, "start": ${t.start === undefined ? -1 : t.start}, "inner": ${hs(L.inner.filter((h, i) => L.used.has(i)))}, "outer": ${hs(L.outer)}, "torches": [${L.torches.map(v2).join(', ')}], "fires": [${L.fires.map(v2).join(', ')}]}`;
});
// места обитания монстров: отдельно для каждого города, чтобы одинаковые звери у разных городов не слились в одно пятно
const groups = {};
for (const s of D.SPAWNS) { if (!s.g) continue; const m = D.MOBS.find(x => x.id === s.mob); if (m.boss) continue; (groups[s.mob + '_' + s.g] = groups[s.mob + '_' + s.g] || []).push(s); }
const rows = [];
for (const [k, a] of Object.entries(groups)) {
  const m = D.MOBS.find(x => x.id === +k.split('_')[0]); if (a.length < 3) continue;
  const xs = a.map(s => s.x), ys = a.map(s => s.y);
  const cx = Math.round(xs.reduce((p, c) => p + c) / a.length), cy = Math.round(ys.reduce((p, c) => p + c) / a.length);
  rows.push(`[${m.id}, "${m.name}", ${m.level}, ${cx}, ${cy}, ${Math.round((Math.max(...xs) - Math.min(...xs)) / 2 * 0.6)}, ${Math.round((Math.max(...ys) - Math.min(...ys)) / 2 * 0.6)}]`);
}
const bosses = D.SPAWNS.filter(s => D.MOBS.find(x => x.id === s.mob).boss).length; void bosses;
const kind = {}, qg = {}, style = {};
for (const n of X.NPCS) { kind[n.tpl] = n.kind === 'quest' ? 'elder' : n.kind === 'tp' ? 'guide' : n.kind === 'shop' ? 'merchant' : n.kind; if (n.qg) qg[n.tpl] = n.qg; const t = X.TOWNS.find(x => x.id === n.town); if (t) style[n.tpl] = t.style; }
const roads = X.ROADS.map(([a, b]) => {
  const A = X.TOWNS.find(t => t.id === a), B = X.TOWNS.find(t => t.id === b);
  const n = Math.ceil(Math.hypot(B.x - A.x, B.y - A.y) / 90) + 1;
  return '[' + Array.from({ length: n }, (_, i) => { const q = X.roadPoint(a, b, i / (n - 1)); return `Vector2(${Math.round(q.x)}, ${Math.round(q.y)})`; }).join(', ') + ']';
});
const spots = X.SPOTS.map(t => `{"id": ${t.id}, "name": "${t.name}", "p": Vector2(${t.x}, ${t.y}), "lv": "${t.lv}", "boss": ${t.boss || 0}}`);
const regions = X.REGIONS.map(r => `Vector3(${r[0]}, ${r[1]}, ${r[2]})`);
const dict = o => '{' + Object.entries(o).map(([k, v]) => `${k}: ${typeof v === 'string' ? '"' + v + '"' : v}`).join(', ') + '}';
const out = `# Создано tools/gen-world.js из src/content.js и src/data.js. Вручную не править.
extends RefCounted
const WORLD_W := ${D.WORLD.w}.0
const WORLD_H := ${D.WORLD.h}.0
const TOWN_R := ${X.TOWN_R}.0
const WAR := Vector3(${X.WAR.x}.0, ${X.WAR.y}.0, ${X.WAR.r}.0)
const WAR_NAME := "${X.WAR.name}"
const DUNGEONS := [${X.DUNGEONS.map(d => `Rect2(${d.x1}.0, ${d.y1}.0, ${d.x2 - d.x1}.0, ${d.y2 - d.y1}.0)`).join(', ')}]
## дороги между городами (ломаные по 25 точек), места охоты, центры типов земли (x, y, тип 0..3)
const ROADS := [${roads.join(',\n\t')}]
const SPOTS := [${spots.join(',\n\t')}]
const REGIONS := [${regions.join(', ')}]
const TOWNS := [${towns.join(',\n\t')}]
## Места обитания монстров: [id, имя, уровень, центр x, центр y, радиус x, радиус y]
const MOB_AREAS := [${rows.join(', ')}]
## род занятий жителя по номеру, у кого общие задания, к какому стилю города относится
const NPC_KIND := ${dict(kind)}
const NPC_QG := ${dict(qg)}
const NPC_STYLE := ${dict(style)}
`;
fs.writeFileSync(path.join(__dirname, '../client/worlddata.gd'), out);
console.log('worlddata.gd: городов ' + X.TOWNS.length + ', областей монстров ' + rows.length);
