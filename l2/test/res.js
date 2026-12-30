'use strict';
/* Проверка воскрешения: умение целителя и свитки. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2res-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {};
let id = 1;
function mk(name, cls, prof, x, lvl) {
  const sess = { send() {}, known: new Set() };
  const char = { id, name, race: 0, cls, prof, adena: 0, items: [], nextUid: 1, level: lvl, quests: {}, hp: 1, mp: 1, exp: 0, sp: 0 };
  const e = w.makePlayer(sess, char); e.id = 1000 + id++; sess.ent = e; e.x = x; e.y = 500; e.level = lvl; w.players.set(e.id, sess); w.ents.set(e.id, e); w.recalc(e); e.hp = e.maxHp; e.mp = e.maxMp; return e;
}
const H = mk('Целитель', 1, 4, 5000, 40), W = mk('Воин', 0, 0, 5100, 30), M = mk('Маг', 1, 3, 5000, 30), N = mk('Новичок', 0, 0, 5050, 5);
H.sess.known.add(W.id); W.sess.known.add(H.id); M.sess.known.add(W.id); N.sess.known.add(W.id);
ok(w.skillsOf(H).some(s => s.id === 41) && !w.skillsOf(M).some(s => s.id === 41) && !w.skillsOf(W).some(s => s.id === 41), 'умение «Воскрешение» есть только у целителя');
for (const t of [240, 241]) ok(X.ITEMS[t] && X.ITEMS[t].res, 'свиток ' + t + ' существует');
const shops = X.NPCS.filter(n => n.kind === 'shop' && !n.cur); ok(shops.every(n => n.stock.includes(240)) && shops.filter(n => n.stock.includes(241)).length >= 2, 'обычный свиток во всех магазинах, великий — в двух дальних');
// умение
W.dead = true; W.hp = 0; H.target = W.id; H.mp = H.maxMp; w.skill(H.sess, 41);
ok(!W.dead && Math.abs(W.hp - Math.ceil(W.maxHp * 0.6)) <= 1, 'целитель воскрешает на 60% здоровья');
ok(H.cds[41] > Date.now() + 50000, 'у умения есть перезарядка');
// не мёртвый / далеко / без цели
H.cds = {}; H.target = W.id; const mp0 = H.mp; w.skill(H.sess, 41); ok(H.mp === mp0, 'живого воскресить нельзя, мана не тратится');
W.dead = true; W.x = 6500; w.skill(H.sess, 41); ok(W.dead, 'слишком далёкого воскресить нельзя'); W.x = 5100;
H.target = 0; w.skill(H.sess, 41); ok(W.dead, 'без цели ничего не происходит');
// свиток
w.addItem(N.char, 240, 2); W.dead = true; N.target = W.id; w.useItem(N.sess, N.char.items.find(i => i.t === 240).u);
ok(!W.dead && Math.abs(W.hp - Math.ceil(W.maxHp * 0.3)) <= 1 && N.char.items.find(i => i.t === 240).n === 1, 'любой герой воскрешает свитком (30%), свиток расходуется');
w.addItem(M.char, 241, 1); W.dead = true; M.target = W.id; w.useItem(M.sess, M.char.items.find(i => i.t === 241).u);
ok(!W.dead && Math.abs(W.hp - Math.ceil(W.maxHp * 0.7)) <= 1 && !M.char.items.find(i => i.t === 241), 'великий свиток: 70% здоровья');
const before = N.char.items.find(i => i.t === 240).n; N.target = H.id; w.useItem(N.sess, N.char.items.find(i => i.t === 240).u); ok(N.char.items.find(i => i.t === 240).n === before, 'на живого свиток не тратится');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
