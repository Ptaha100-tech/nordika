// Переносит данные мира с сервера в клиент: города с планировкой, места монстров, жители.
// Запуск: node tools/gen-world.js  — после любого изменения городов, жителей или мест монстров в src/.
const fs = require('fs'), path = require('path');
process.env.DATA_DIR = process.env.DATA_DIR || fs.mkdtempSync('/tmp/l2gen');
const D = require('../src/data'), X = require('../src/content');
const v2 = p => `Vector2(${p.x}, ${p.y})`;
const towns = X.TOWNS.map(t => {
  const L = X.LAYOUT[t.id];
  const hs = a => '[' + a.map(h => `Vector3(${h.x}, ${h.y}, ${h.v})`).join(', ') + ']';
  return `{"id": ${t.id}, "name": "${t.name}", "p": Vector2(${t.x}, ${t.y}), "r": ${t.r}.0, "lv": "${t.lv}", "style": ${t.style}, "start": ${t.start === undefined ? -1 : t.start}, "inner": ${hs(L.inner)}, "outer": ${hs(L.outer)}, "torches": [${L.torches.map(v2).join(', ')}], "fires": [${L.fires.map(v2).join(', ')}]}`;
});
// места обитания монстров: отдельно для каждого города, чтобы одинаковые звери у разных городов не слились в одно пятно
const groups = {};
for (const s of D.SPAWNS) { const m = D.MOBS.find(x => x.id === s.mob); if (m.boss) continue; const t = D.nearestTown(s); (groups[s.mob + '_' + t.id] = groups[s.mob + '_' + t.id] || []).push(s); }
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
const dict = o => '{' + Object.entries(o).map(([k, v]) => `${k}: ${typeof v === 'string' ? '"' + v + '"' : v}`).join(', ') + '}';
const out = `# Создано tools/gen-world.js из src/content.js и src/data.js. Вручную не править.
extends RefCounted
const WORLD_W := ${D.WORLD.w}.0
const WORLD_H := ${D.WORLD.h}.0
const TOWN_R := ${X.TOWN_R}.0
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
