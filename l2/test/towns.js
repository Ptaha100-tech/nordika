'use strict';
/* Города и расовые старты: планировка, жители, телепорты, обзор через сетку. Без сети. */
process.env.DATA_DIR = require('fs').mkdtempSync('/tmp/l2towns');
const X = require('../src/content'), D = require('../src/data');
const { World } = require('../src/world');
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const w = new World();

ok(X.TOWNS.length === 15 && X.TOWNS.filter(t => t.closed).length === 4, '15 городов: 5 стартовых (4 закрытых) и 10 общих');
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
for (const id of [5, 6, 7, 8]) { const t = X.TOWNS.find(x => x.id === id); ok(D.SPAWNS.filter(s => s.mob <= 5 && Math.hypot(s.x - t.x, s.y - t.y) < 3000).length >= 50, t.name + ': рядом земли для первых уровней'); }
// материк
ok(D.WORLD.w >= 60000 && D.WORLD.h >= 45000, 'карта — один большой материк: ' + D.WORLD.w + '×' + D.WORLD.h);
const seen = new Set([1]); for (let k = 0; k < 20; k++) for (const [p, q] of X.ROADS) { if (seen.has(p)) seen.add(q); if (seen.has(q)) seen.add(p); }
ok(seen.size === X.TOWNS.length, 'все города связаны дорогами');
ok(X.TOWNS.every(t => t.x > 500 && t.y > 500 && t.x < D.WORLD.w - 500 && t.y < D.WORLD.h - 500), 'города внутри карты');
let minGap = 1e9; for (const a of X.TOWNS) for (const b of X.TOWNS) if (a !== b) minGap = Math.min(minGap, Math.hypot(a.x - b.x, a.y - b.y));
ok(minGap > 9000, 'между городами не меньше 9 000 шагов (' + Math.round(minGap) + ')');
ok(X.SPOTS.every(sp => !D.inSafe(sp) && sp.x < D.WORLD.w && sp.y < D.WORLD.h), 'места охоты вне городов и внутри карты');
ok(X.SPOTS.filter(sp => sp.boss).every(sp => D.SPAWNS.some(m => m.mob === sp.boss && Math.hypot(m.x - sp.x, m.y - sp.y) < 100)), 'рейд-боссы живут в своих местах охоты');
ok(D.SPAWNS.length > 1800, 'зверей на материке: ' + D.SPAWNS.length);
const givers = new Set(X.NPCS.filter(n => n.kind === 'quest').map(n => X.giverOf(n)));
ok(X.QUESTS.every(q => givers.has(q.giver)), 'у каждого задания есть житель, который его выдаёт');
for (const t of X.TOWNS.filter(t => !t.closed && t.id > 4)) ok(X.QUESTS.filter(q => q.giver === 100 + t.id * 10 + 1 && q.name.startsWith('Охота:')).length === 3 && X.QUESTS.filter(q => q.giver === 100 + t.id * 10 + 1).length >= 8, t.name + ': три охоты и ещё линейки заданий у старосты');
// телепорты
const townIds = (c, h) => w.tpDests(c, h).filter(t => !t.spot).map(t => t.id).sort((a, b) => a - b).join();
ok(townIds({ race: 0 }, 1) === '2,3,4,9,10,11,12,13,14,15', 'человек из Деревни: только общие города');
ok(townIds({ race: 1 }, 5) === '1,2,3,4,9,10,11,12,13,14,15', 'эльф из своей Рощи: общие города');
ok(w.tpDests({ race: 0 }, 1).some(t => t.spot) && w.tpDests({ race: 0 }, 1).every(t => !t.spot || Math.hypot(t.x - X.TOWNS[0].x, t.y - X.TOWNS[0].y) <= 24000), 'есть места охоты не дальше 24 000 шагов');
ok(w.tpDests({ race: 3 }, 1).some(t => t.id === 8) && !w.tpDests({ race: 3 }, 1).some(t => t.id === 5), 'орку открыт только свой стартовый город');
const nearOpen = h => X.TOWNS.filter(t => !t.closed).sort((a, b) => Math.hypot(a.x - h.x, a.y - h.y) - Math.hypot(b.x - h.x, b.y - h.y))[0];
const r5 = X.TOWNS.find(t => t.id === 5), nb = nearOpen(r5);
ok(w.tpPrice(5, nb, 1) === 0 && w.tpPrice(1, X.TOWNS.find(t => t.id === 2), 40) > 0, 'из стартового города в ближайший общий бесплатно, остальное платно');
const far = X.TOWNS.find(t => t.id === 4), near = X.TOWNS.find(t => t.id === 2);
ok(w.tpPrice(1, far, 60) > w.tpPrice(1, near, 60) && w.tpPrice(1, near, 5) < w.tpPrice(1, near, 60), 'дальше — дороже, новичкам дешевле');
// обзор через сетку
const mk = (x, y, id) => { const sess = { sent: [], send(b) { this.sent.push(b); }, known: null }; const Known = w.ents.values().next().value && null; return sess; };
const fake = (id, x, y) => ({ id, type: 0, x, y, dead: false, name: 'p' + id, tpl: 0, hx: 0, hp: 10, maxHp: 10, speed: 100, moving: false, dx: x, dy: y, level: 1, char: {} });
const sessOf = e => { const s = { sent: [], send(b) { this.sent.push(b); }, ent: e, known: new Set() }; e.sess = s; w.ents.set(e.id, e); w.players.set(e.id, s); return s; };
const t5 = X.TOWNS.find(t => t.id === 5);
const pa = fake(9001, t5.x, t5.y + 40), pb = fake(9002, t5.x + 100, t5.y), pc = fake(9003, t5.x + 20000, t5.y);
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
