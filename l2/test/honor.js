'use strict';
/* Честь, Поле Раздора, дуэли, интендант: проверка без сети. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2hon-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
let msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.statusPacket = () => Buffer.alloc(1); w.tell = () => {}; w.broadcast = t => msgs.push(t);
let id = 1;
function mk(name, x, y, lvl, acc, ip) {
  const sess = { send() {}, ip: ip || ('1.1.1.' + id) };
  const char = { id, name, account: acc || ('acc' + id), race: 0, cls: 0, adena: 100000, items: [], nextUid: 1, level: lvl, quests: {} };
  const e = { id: id++, type: 0, name, level: lvl, exp: 0, sp: 0, dead: false, char, sess, hp: 1000, maxHp: 1000, mp: 1, x, y, party: null, hx: 0, known: new Set(), mod: {}, st: { patk: 100, matk: 100, pdef: 30, mdef: 30, atkSpd: 1, speed: 100, range: 40 }, atk: 100 };
  sess.ent = e; sess.known = new Set(); w.players.set(e.id, sess); w.ents.set(e.id, e); return e;
}
const WZ = X.WAR, FIELD = { x: 6000, y: 6000 };
const K = mk('Убийца', FIELD.x, FIELD.y, 40), V = mk('Жертва', FIELD.x + 40, FIELD.y, 40);
const fight = (a, b) => { b.dead = false; b.hp = b.maxHp; b.pvp = true; w.die(b, a); };

// --- честь
fight(K, V);
ok(K.char.honor > 0 && K.char.kills === 1 && V.char.deaths === 1, 'честная победа даёт честь и записывает счёт: ' + K.char.honor);
const h1 = K.char.honor; fight(K, V);
ok(K.char.honor === h1, 'та же жертва подряд: чести нет');
const S2 = mk('Свой', FIELD.x, FIELD.y + 40, 40, K.char.account); fight(K, S2);
ok(K.char.honor === h1, 'тот же аккаунт: чести нет');
const I2 = mk('СоседПоСети', FIELD.x, FIELD.y + 80, 40, null, K.sess.ip); fight(K, I2);
ok(K.char.honor === h1, 'тот же сетевой адрес: чести нет');
const WK = mk('Слабак', FIELD.x, FIELD.y + 120, 20); fight(K, WK);
ok(K.char.honor === h1, 'слабая жертва (разница 20 уровней): чести нет');
const STR = mk('Сильный', FIELD.x, FIELD.y + 160, 50); fight(K, STR);
ok(K.char.honor > h1, 'жертва сильнее даёт больше: ' + (K.char.honor - h1));
ok(K.streak === 2 && K.char.bestStreak === 2, 'серия побед растёт (' + K.streak + ')');
V.streak = 5; const K2 = mk('Другой', FIELD.x + 5, FIELD.y, 40); msgs = []; fight(K2, V);
ok(msgs.some(t => /остановил серию/.test(t)) && V.streak === 0, 'остановленная серия объявляется всем');
// мирного убивать — по-старому красный, чести нет
const P = mk('Мирный', FIELD.x + 5, FIELD.y + 300, 40); const hk = K2.char.honor || 0; P.pvp = false; w.die(P, K2);
ok(w.isRed(K2) && (K2.char.honor || 0) === hk, 'убийство мирного: красный ник, чести нет');

// --- интендант
const Q = X.NPCS.find(n => n.tpl === 601); ok(Q && Q.cur === 'honor' && Q.kind === 'shop', 'интендант есть, платят честью');
ok(X.NPCS.filter(n => n.cur === 'honor').length === X.TOWNS.length, 'интендант в каждом городе: ' + X.TOWNS.length);
w.npcs = w.npcs || [];
const qe = [...w.ents.values()].find(n => n.type === 2 && n.npc && n.npc.cur === 'honor'); 
if (qe) {
  K.x = qe.x + 30; K.y = qe.y; K.char.honor = 100; K.level = 70;
  msgs = []; w.buy(K.sess, qe.id, 345, 1); ok(!K.char.items.length && K.char.honor === 100, 'дорогая вещь без чести не продаётся');
  K.char.honor = 3000; w.buy(K.sess, qe.id, 345, 1); ok(K.char.items.some(i => i.t === 345) && K.char.honor === 500, 'покупка за честь списывает честь, адена цела: ' + K.char.honor);
  ok(K.char.adena === 100000, 'адена не тронута');
  w.buy(K.sess, qe.id, 346, 5); ok(K.char.honor === 375 && K.char.items.find(i => i.t === 346).n === 5, 'знаки доблести стопкой');
  const it = K.char.items.find(i => i.t === 346); w.sell(K.sess, it.u, 1); ok(it.n === 5, 'интенданту продать нельзя');
} else ok(false, 'интендант создан в мире');

// --- Поле Раздора
const A = mk('ВоинА', WZ.x, WZ.y, 40), B = mk('ВоинБ', WZ.x + 100, WZ.y, 40), C = mk('Новичок', WZ.x + 50, WZ.y, 10);
w.pvpTick(Date.now());
ok(A.warZone && A.pvp && A.warAuto && B.warZone, 'вход на Поле Раздора включает PvP сам');
ok(!C.warZone && !C.pvp, 'новичку PvP на поле не включается');
ok(w.pvpOk(A, B) && w.pvpOk(B, A), 'на поле бьют друг друга без кнопки');
msgs = []; w.pvpToggle(A.sess, 0); ok(A.pvp, 'на поле выключить PvP нельзя');
const base = X.WAR.honorK; const bf = A.char.honor | 0; fight(A, B);
ok((A.char.honor | 0) - bf >= 2, 'на поле честь ×' + base + ': ' + ((A.char.honor | 0) - bf));
A.x = FIELD.x + 5000; A.y = FIELD.y; A.pvpLock = 0; w.pvpTick(Date.now() + 1);
ok(!A.warZone && !A.pvp, 'вышел с поля: PvP снова выключен');
const ex = require(src + 'world'); 

// --- дуэль
const D1 = mk('Дуэлянт1', 3000, 3000, 30), D2 = mk('Дуэлянт2', 3100, 3000, 30), D3 = mk('Лишний', 3050, 3000, 30);
const town = X.TOWNS[0]; D1.x = town.x; D1.y = town.y; D2.x = town.x + 60; D2.y = town.y;
ok(!w.pvpOk(D1, D2), 'без дуэли в городе не бьют');
w.duelAction(D1.sess, 2, D2.id); ok(D2.duelReq && D2.duelReq.from === D1.id, 'вызов дошёл');
w.duelAction(D2.sess, 3, 0); ok(D1.duel && D2.duel, 'дуэль принята');
ok(!w.pvpOk(D1, D2) && w.pvpWhy(D1, D2).includes('Дуэль'), 'в первые 3 секунды бить нельзя');
D1.duel.startAt = D2.duel.startAt = Date.now() - 1;
ok(w.pvpOk(D1, D2) && w.pvpOk(D2, D1), 'после отсчёта бьют даже в городе');
w.duelAction(D3.sess, 2, D1.id); ok(!D1.duelReq, 'нельзя вызвать занятого дуэлью');
const kk = D1.char.kills | 0; D2.hp = 5; for (let i = 0; i < 40 && D2.hp > 1; i++) w.strike(D1, D2, { mult: 50 });   // удар может промахнуться
ok(D2.hp === 1 && !D2.dead && !D1.duel && !D2.duel, 'проигравший остаётся с 1 здоровьем, дуэль окончена');
ok((D1.char.kills | 0) === kk && !w.isRed(D1) && !D1.char.honor, 'дуэль не даёт чести, кармы и убийств');
w.duelAction(D1.sess, 2, D2.id); w.duelAction(D2.sess, 4, 0); ok(!D1.duel && !D2.duel, 'отказ отменяет вызов');
w.duelAction(D1.sess, 2, D2.id); w.duelAction(D2.sess, 3, 0); D1.duel.startAt = D2.duel.startAt = Date.now() - 1;
D2.x = D1.x + 3000; w.duelTick(D1, Date.now()); ok(!D1.duel, 'убежавший проигрывает дуэль');
const far = mk('Далеко', 30000, 5000, 30); w.duelAction(D1.sess, 2, far.id); ok(!far.duelReq, 'вызвать издалека нельзя');
// снаряжение: урон по игрокам
const R = mk('Ринг', 7000, 7000, 40), T = mk('Цель', 7040, 7000, 40); R.pvp = T.pvp = true; w.hit = (d, b) => ({ dmg: b, flag: 0 });
const avg = (a, d) => { let sum = 0; for (let i = 0; i < 20; i++) { d.hp = d.maxHp = 1e9; w.strike(a, d, {}); sum += 1e9 - d.hp; } return sum / 20; };
const plain = avg(R, T); R.mod = { pvpDmg: 0.2 }; const boosted = avg(R, T); R.mod = {}; T.mod = { pvpRed: 0.2 }; const reduced = avg(R, T);
ok(boosted > plain * 1.15 && reduced < plain * 0.85, 'бижутерия Раздора: урон по игрокам ' + plain + ' → ' + boosted + ', защита ' + reduced);
const mob = { id: 999, type: 1, hp: 1e9, maxHp: 1e9, level: 40, def: 30, x: 7000, y: 7000, atk: 100 }; w.ents.set(999, mob); R.mod = { pvpDmg: 0.5 };
const m0 = 1e9; w.strike(R, mob, {}); const mdmg = m0 - mob.hp; R.mod = {}; mob.hp = 1e9; w.strike(R, mob, {}); ok(mdmg === m0 - mob.hp, 'по монстрам бонусы PvP не действуют');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
