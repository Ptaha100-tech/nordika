'use strict';
/* Линейки заданий: «поговори», «любые монстры», «подземелье», «победы над игроками». Без сети. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2qst-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), D = require(src + 'data');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
let msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.statusPacket = () => Buffer.alloc(1); w.tell = () => {}; w.broadcast = t => msgs.push(t); w.sendQuests = () => {};
let id = 1;
function mk(name, lvl) {
  const sess = { send() {}, ip: '9.9.9.' + id };
  const char = { id, name, account: 'a' + id, race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: lvl, quests: {} };
  const e = { id: id++, type: 0, name, level: lvl, exp: 0, sp: 0, dead: false, char, sess, hp: 1000, maxHp: 1000, mp: 1, x: 100, y: 100, party: null, hx: 0, known: new Set(), mod: {}, st: null };
  sess.ent = e; sess.known = new Set(); w.players.set(e.id, sess); w.ents.set(e.id, e); return e;
}
const take = (e, qid) => { e.char.quests[qid] = { n: 0, s: 0 }; };

// --- данные
const ids = new Set(); let dup = 0; for (const q of X.QUESTS) { if (ids.has(q.id)) dup++; ids.add(q.id); }
ok(dup === 0, 'номера заданий не повторяются: ' + X.QUESTS.length);
ok(X.QUESTS.every(q => q.mob || q.ref || q.any || q.dun || q.visit || q.pvp), 'у каждого задания есть цель');
ok(X.QUESTS.every(q => D.MOBS.some(m => m.id === (q.mob || q.ref))), 'у каждого задания есть монстр для расчёта опыта');
ok(X.QUESTS.every(q => !q.prev || X.QUESTS.some(p => p.id === q.prev)), 'цепочки заданий не оборваны');
ok(X.QUESTS.every(q => (q.items || []).every(([t]) => X.ITEMS[t])), 'все награды-предметы существуют');
const lines = new Set(X.QUESTS.filter(q => q.line).map(q => q.line));
ok(['Путь новичка', 'Чистка округи', 'Подземелье', 'Закон арены'].every(l => lines.has(l)), 'линейки на месте: ' + [...lines].join(', '));
const giversWithLines = new Set(X.QUESTS.filter(q => q.line === 'Закон арены').map(q => q.giver));
ok(giversWithLines.size >= 10, 'линейки есть у ' + giversWithLines.size + ' старост');
ok(X.QUESTS.every((q, i, a) => !i || a[i - 1].lvl <= q.lvl), 'список отсортирован по уровню');
// награда по опыту положительная, а через предложения старосты видны все линейки
const A = mk('Новичок', 1);
const offers = w.questOffers(A.char, 1, 2);
ok(offers.some(o => o.name.startsWith('Путь новичка')) && offers.some(o => o.name === 'Охота на волков'), 'у первого старосты на старте несколько линеек: ' + offers.map(o => o.name).join(' | '));
ok(X.QUESTS.every(q => w.questExp(q) > 0), 'опыт за любое задание больше нуля');

// --- «поговори»
take(A, 300); w.questVisit(A.sess, 'buff'); ok(A.char.quests[300].s === 0, 'не тот житель: не засчитано');
w.questVisit(A.sess, 'shop'); ok(A.char.quests[300].s === 1, 'торговец: задание выполнено');
w.questVisit(A.sess, 'shop'); ok(A.char.quests[300].s === 1, 'повторный разговор ничего не ломает');

// --- любые монстры
const wolf = { tpl: 1, level: 1, x: 100, y: 100 }, boss = { tpl: 99999, level: 99, x: 100, y: 100 };
take(A, 303); for (let i = 0; i < 7; i++) w.onKill(A, wolf, true);
ok(A.char.quests[303].n === 7 && A.char.quests[303].s === 0, 'семь убитых из восьми');
w.onKill(A, boss, true); ok(A.char.quests[303].n === 7, 'монстр чужого уровня не считается');
w.onKill(A, wolf, true); ok(A.char.quests[303].s === 1, 'восьмой: задание выполнено');

// --- подземелье
const dg = X.DUNGEONS[0], inDg = { tpl: dg.mobs ? (Array.isArray(dg.mobs) ? (dg.mobs[0].tpl || dg.mobs[0]) : 1) : 1, level: dg.lvl, x: (dg.x1 + dg.x2) / 2, y: (dg.y1 + dg.y2) / 2 };
const dq = X.QUESTS.find(q => q.dun === dg.id); ok(!!dq, 'есть задание на подземелье «' + dg.name + '»');
take(A, dq.id); w.onKill(A, { tpl: 1, level: 5, x: 100, y: 100 }, true); ok(A.char.quests[dq.id].n === 0, 'убийство вне подземелья не считается');
for (let i = 0; i < dq.need; i++) w.onKill(A, inDg, true); ok(A.char.quests[dq.id].s === 1, 'зачистка подземелья засчитана');
const bq = X.QUESTS.find(q => q.prev === dq.id); ok(bq && bq.mob === dg.boss, 'следом идёт убийство хозяина подземелья');
take(A, bq.id); w.onKill(A, { tpl: dg.boss, level: dg.lvl, x: inDg.x, y: inDg.y }, true); ok(A.char.quests[bq.id].s === 1, 'хозяин убит: задание выполнено');

// --- победы над игроками
const K = mk('Боец', 40), V = mk('Противник', 40); K.x = V.x = 6000; K.y = V.y = 6000;
const pq = X.QUESTS.find(q => q.pvp); take(K, pq.id);
V.pvp = true; w.die(V, K);
ok(K.char.quests[pq.id].n === 1, 'победа над игроком с честью засчитана');
V.dead = false; V.hp = V.maxHp; V.pvp = true; w.die(V, K);
ok(K.char.quests[pq.id].n === 1, 'та же жертва подряд (чести нет): не засчитано');

console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
