'use strict';
/* Проверка PvP без сети: кнопка, города, красный ник, очищение, потери. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2pvp-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.statusPacket = () => Buffer.alloc(1); w.tell = () => {};
let id = 1;
function mk(name, x, y, lvl) {
  const sess = { send() {} };
  const char = { id: id, name, race: 0, cls: 0, adena: 100000, items: [], nextUid: 1, level: lvl, quests: {} };
  const e = { id: id++, type: 0, name, level: lvl, exp: 0, sp: 0, dead: false, char, sess, hp: 100, maxHp: 100, mp: 1, x, y, party: null, hx: 0 };
  sess.ent = e; w.players.set(e.id, sess); w.ents.set(e.id, e); return e;
}
const A = mk('A', 6000, 6000, 30), B = mk('B', 6050, 6000, 30), T = mk('T', require('../src/content').TOWNS[0].x, require('../src/content').TOWNS[0].y, 30), T2 = mk('T2', require('../src/content').TOWNS[0].x + 20, require('../src/content').TOWNS[0].y, 30), L = mk('L', 6050, 6050, 5);
ok(!w.pvpOk(A, B), 'без кнопки бить нельзя');
w.pvpToggle(A.sess, 1); ok(A.pvp && w.pvpOk(A, B) && !w.pvpOk(B, A), 'с кнопкой можно бить, обратное — нет');
T.pvp = true; ok(!w.pvpOk(T, T2), 'в городе нельзя даже с кнопкой');
ok(!w.pvpOk(A, L), 'новичков (ниже 15) бить нельзя');
w.pvpToggle(L.sess, 1); ok(!L.pvp, 'новичок не может включить PvP');
w.pvpHit(A, B); w.pvpToggle(A.sess, 0); ok(A.pvp, 'после схватки выключить нельзя');
A.pvpLock = 0; w.pvpToggle(A.sess, 0); ok(!A.pvp, 'потом выключается');
w.pvpToggle(A.sess, 1);
// убийство невоюющего: красный
w.die(B, A); ok(A.char.karma === 1 && A.char.pkn === 1 && w.isRed(A), 'убийство «мирного» делает красным, долг 1 монстр');
B.dead = false; w.die(B, A); ok(A.char.karma === 3, 'второе убийство: долг растёт (1+2=3)');
B.dead = false; B.pvp = true; const k0 = A.char.karma; w.die(B, A); ok(A.char.karma === k0, 'убийство воюющего (с кнопкой) без последствий');
// красного может бить любой
ok(w.pvpOk(B, A), 'красного может бить любой без кнопки');
// очищение
const mob = { type: 1, level: 30 }, weak = { type: 1, level: 3 };
w.pvpWash(A, weak); ok(A.char.karma === 3, 'слабые монстры не очищают');
w.pvpWash(A, mob); w.pvpWash(A, mob); w.pvpWash(A, mob); ok(A.char.karma === 0 && !w.isRed(A) && A.char.pkn === 0, 'три монстра — очистились');
// потери красного
const R = mk('R', 6100, 6100, 30); R.char.karma = 2; R.char.adena = 50000;
R.char.items.push({ u: 1, t: 100, n: 20, eq: false }, { u: 2, t: 1, n: 1, eq: true }, { u: 3, t: 10, n: 1, eq: false });
let lostAny = 0, kept = true;
for (let i = 0; i < 200; i++) {
  R.char.adena = 50000; R.char.items = [{ u: 1, t: 100, n: 20, eq: false }, { u: 2, t: 1, n: 1, eq: true }, { u: 3, t: 10, n: 1, eq: false }];
  const K = mk('K' + i, 0, 0, 30); K.char.adena = 0; K.char.items = [];
  w.pvpLoot(R, K);
  if (R.char.adena < 50000 || R.char.items.length !== 3 || R.char.items[0].n !== 20) lostAny++;
  if (!R.char.items.find(i => i.eq)) kept = false;
  if (K.char.adena !== 50000 - R.char.adena) kept = false;
}
ok(lostAny > 20 && lostAny < 200, 'потери случайные: бывают и пустые (' + lostAny + ' из 200)');
ok(kept, 'надетое не теряется, потерянное достаётся убийце');
// пакеты
const { Reader, Framer } = require(src + 'proto');
const pk = new Reader(new Framer(65535).push(w.pvpPacket(R))[0]); pk.u8(); ok(pk.i32() === R.id && pk.u8() === 2 && pk.i32() === 2, 'пакет PvP: красный ник и долг');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
