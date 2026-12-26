'use strict';
/* Города и расовые старты: планировка, жители, телепорты, обзор через сетку. Без сети. */
process.env.DATA_DIR = require('fs').mkdtempSync('/tmp/l2towns');
const X = require('../src/content'), D = require('../src/data');
const { World } = require('../src/world');
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const w = new World();

ok(X.TOWNS.length === 8, '8 городов: 4 общих и 4 стартовых');
for (let race = 0; race < 5; race++) { const t = X.startTown(race); ok(t && t.start === race, 'у расы ' + race + ' свой стартовый город: ' + t.name); }
ok(new Set([0, 1, 2, 3, 4].map(r => X.startTown(r).id)).size === 5, 'стартовые города разные');
for (const t of X.TOWNS) {
  const kinds = X.NPCS.filter(n => n.town === t.id).map(n => n.kind);
  ok(['shop', 'quest', 'tp', 'master', 'buff'].every(k => kinds.includes(k)), t.name + ': торговец, староста, проводник, наставник, баффер');
  const far = X.NPCS.filter(n => n.town === t.id).every(n => Math.hypot(n.x - t.x, n.y - t.y) < t.r);
  ok(far, t.name + ': все жители внутри безопасной зоны');
}
const tpls = X.NPCS.map(n => n.tpl); ok(new Set(tpls).size === tpls.length, 'номера жителей не повторяются');
ok(X.NPCS.filter(n => n.kind === 'quest' && n.qg === 2).length === 4, 'старосты рас выдают задания Ивара');
ok(D.SPAWNS.filter(s => D.inSafe(s)).length === 0, 'монстры не живут в городах');
ok(D.SPAWNS.every(s => s.x >= 0 && s.y >= 0 && s.x <= D.WORLD.w && s.y <= D.WORLD.h), 'все точки монстров внутри карты');
for (const id of [5, 6, 7, 8]) { const t = X.TOWNS.find(x => x.id === id); ok(D.SPAWNS.filter(s => s.mob <= 5 && Math.hypot(s.x - t.x, s.y - t.y) < 2000).length >= 40, t.name + ': рядом земли для первых уровней'); }
// телепорты
ok(JSON.stringify(w.tpDests({ race: 0 }, 1).map(t => t.id)) === '[2,3,4]', 'человек из Деревни: только общие города');
ok(JSON.stringify(w.tpDests({ race: 1 }, 5).map(t => t.id)) === '[1,2,3,4]', 'эльф из своей Рощи: общие города');
ok(w.tpDests({ race: 3 }, 1).some(t => t.id === 8) && !w.tpDests({ race: 3 }, 1).some(t => t.id === 5), 'орку открыт только свой стартовый город');
ok(w.tpPrice(5, X.TOWNS[0]) === 0 && w.tpPrice(1, X.TOWNS[1]) === X.TP_PRICE, 'из стартового города в Деревню бесплатно, остальное платно');
// обзор через сетку
const mk = (x, y, id) => { const sess = { sent: [], send(b) { this.sent.push(b); }, known: null }; const Known = w.ents.values().next().value && null; return sess; };
const fake = (id, x, y) => ({ id, type: 0, x, y, dead: false, name: 'p' + id, tpl: 0, hx: 0, hp: 10, maxHp: 10, speed: 100, moving: false, dx: x, dy: y, level: 1, char: {} });
const sessOf = e => { const s = { sent: [], send(b) { this.sent.push(b); }, ent: e, known: new Set() }; e.sess = s; w.ents.set(e.id, e); w.players.set(e.id, s); return s; };
const t5 = X.TOWNS.find(t => t.id === 5);
const pa = fake(9001, t5.x, t5.y + 40), pb = fake(9002, t5.x + 100, t5.y), pc = fake(9003, 2000, 2000);
const sa = sessOf(pa); sessOf(pb); sessOf(pc);
w.buildGrid(); w.refreshView(sa);
ok(sa.known.has(9002) && !sa.known.has(9003), 'видны соседи по городу, а не игроки из другого края карты');
ok(X.NPCS.filter(n => n.town === 5).every(n => sa.known.has(268400000 + n.tpl)), 'жители своего города видны');
ok(![...sa.known].some(id => { const e = w.ents.get(id); return e && Math.hypot(e.x - pa.x, e.y - pa.y) > 1500; }), 'никого дальше радиуса обзора');
pb.x = t5.x + 3000; w.buildGrid(); w.refreshView(sa);
ok(!sa.known.has(9002), 'ушедший игрок пропадает из обзора');
// нагрузка: 600 игроков и тик
const t0 = process.hrtime.bigint();
for (let i = 0; i < 600; i++) { const t = X.TOWNS[i % 8]; const e = fake(10000 + i, t.x + Math.random() * 600 - 300, t.y + Math.random() * 600 - 300); e.level = 5; e.st = { range: 40, atkSpd: 300 }; e.combatUntil = 0; e.atkAt = 0; sessOf(e); }
for (let k = 0; k < 20; k++) { w.buildGrid(); for (const s of w.players.values()) w.refreshView(s); }
const ms = Number(process.hrtime.bigint() - t0) / 1e6 / 20;
console.log('  обзор для 600 игроков: ' + ms.toFixed(1) + ' мс за круг'); ok(ms < 150, 'обзор 600 игроков быстрее 150 мс');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
