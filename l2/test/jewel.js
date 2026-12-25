'use strict';
/* Проверка бижутерии, рейд-боссов и снятия баффов при смерти. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2jew-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), D = require(src + 'data');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {}; w.broadcast = t => msgs.push(t);
const sess = { send() {} };
const char = { id: 1, name: 'Т', race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: 80, quests: {}, hp: 1, mp: 1, exp: 0, sp: 0 };
const e = w.makePlayer(sess, char); sess.ent = e; w.players.set(e.id, sess); w.ents.set(e.id, e); w.recalc(e);
const base = { ...e.st }, baseHp = e.maxHp;
for (const t of [300, 303, 306, 309]) w.addItem(char, t, 1);
ok(X.SLOTS.length === 7 && X.ITEMS[300].slot === 4 && X.ITEMS[301].slot === 5 && X.ITEMS[302].slot === 6, 'слоты: кольцо, серьга, ожерелье');
const ringIds = [300, 303, 306].map(t => char.items.find(i => i.t === t).u);
for (const u of ringIds) w.useItem(sess, u);
ok(char.items.filter(i => i.eq && X.ITEMS[i.t].slot === 4).length === 2, 'носить можно два кольца, третье вытесняет первое');
w.addItem(char, 301, 1); w.addItem(char, 304, 1); w.addItem(char, 307, 1); for (const t of [301, 304, 307]) w.useItem(sess, char.items.find(i => i.t === t).u);
ok(char.items.filter(i => i.eq && X.ITEMS[i.t].slot === 5).length === 2, 'две серьги');
w.addItem(char, 302, 1); w.addItem(char, 305, 1); w.useItem(sess, char.items.find(i => i.t === 302).u); w.useItem(sess, char.items.find(i => i.t === 305).u);
ok(char.items.filter(i => i.eq && X.ITEMS[i.t].slot === 6).length === 1 && char.items.find(i => i.t === 305).eq, 'одно ожерелье, новое заменяет старое');
ok(e.st.mdef > base.mdef + 20, 'бижутерия даёт защиту от магии (' + base.mdef + ' → ' + e.st.mdef + ')');
// редкая бижа
let allRare = true; for (let b = 0; b < 6; b++) for (let k = 0; k < 3; k++) { const T = X.ITEMS[320 + b * 3 + k]; if (!(T && T.rare && T.fx && T.slot === 4 + k)) allRare = false; }
ok(allRare, 'у 6 боссов по 3 редких предмета (кольцо, серьга, ожерелье) с особыми бонусами');
char.items = []; w.addItem(char, 335, 1); w.addItem(char, 336, 1); w.addItem(char, 337, 1); for (const t of [335, 336, 337]) w.useItem(sess, char.items.find(i => i.t === t).u);
ok(e.mod.crit > 0.085 && e.mod.dmgRed > 0 && e.st.patk > base.patk * 1.06, 'набор Владыки: крит, меньше урона, атака (крит +' + e.mod.crit.toFixed(2) + ')');
ok(w.md(e, 'crit') <= 0.3, 'предельные значения соблюдаются');
const e2 = w.ents.get(w.ents.size ? [...w.ents.keys()][0] : 0);
// боссы
const bosses = [...w.ents.values()].filter(m => m.type === 1 && m.boss && !D.MOBS.find(x => x.id === m.tpl).dun);
ok(bosses.length === 6, 'в мире 6 рейд-боссов (и ещё один в подземелье)');
const norm = D.MOBS.find(m => m.id === 6), bossM = D.MOBS.find(m => m.id === 25);
ok(D.MOBS.find(m => m.id === 23).hp > D.MOBS.find(m => m.id === 5).hp * 10, 'здоровье босса в десятки раз больше обычного');
const kill = (mobTpl) => { const m = bosses.find(b => b.tpl === mobTpl); const k = w.makePlayer(sess, { ...char, items: [], adena: 0 }); k.level = 80; return { m, k }; };
let hits = 0, N = 4000;
for (let i = 0; i < N; i++) { char.items = []; char.adena = 0; w.onKill(e, bosses.find(b => b.tpl === 26)); if (char.items.some(t => t.t >= 335)) hits++; }
ok(hits / N > 0.02 && hits / N < 0.2, 'шанс редкой бижи низкий: ' + (hits / N * 100).toFixed(1) + '% за убийство');
char.items = []; char.adena = 0; w.onKill(e, bosses.find(b => b.tpl === 26)); ok(char.adena >= 400000, 'за босса большая награда адены (' + char.adena + ')');
// смерть снимает баффы
const npcB = { id: 99 }; char.buffs = { 1: Date.now() + 100000, 2: Date.now() + 100000 }; w.recalc(e); e.dead = false;
w.die(e, bosses[0]); ok(Object.keys(char.buffs).length === 0 && msgs.some(m => /снял/.test(m)), 'смерть снимает все баффы');
const bm = bosses[0]; bm.hp = 0; bm.dead = false; w.die(bm, e); ok(bm.respawnAt - Date.now() > 19 * 60000 && bm.respawnAt - Date.now() < 41 * 60000, 'босс возрождается через 20–40 минут');
ok(msgs.some(m => /повержен/.test(m)), 'всем объявлено об убийстве босса');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
