'use strict';
/* Зверь не должен дёргаться на границе привязки и «терять» урон: возвращается домой и не цепляется заново. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2leash-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
w.sysmsg = () => {}; w.sendInv = () => {}; w.statusPacket = () => Buffer.alloc(1); w.tell = () => {};
const m = [...w.ents.values()].find(e => e.type === 1 && !e.boss && e.aggro);
const sess = { send() {}, known: new Set() };
const char = { id: 1, name: 'A', race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: 60, quests: {} };
const p = { id: 999999, type: 0, name: 'A', level: 60, exp: 0, sp: 0, dead: false, char, sess, hp: 1e6, maxHp: 1e6, mp: 1, x: m.homeX + 900, y: m.homeY, party: null, hx: 0, speed: 120, st: { patk: 50, pdef: 100, atkSpd: 330, range: 40 } };
sess.ent = p; w.players.set(p.id, sess); w.ents.set(p.id, p);
m.target = p.id; m.x = m.homeX + 705; m.y = m.homeY;
const hp0 = m.maxHp; let flips = 0, last = false;
for (let i = 0; i < 400; i++) {
  w.step(0.1);
  if (m.ret !== last) { flips++; last = m.ret; }
  if (m.ret) { const r = w.strike(p, m); if (r && r.dmg > 0) { ok(false, 'по возвращающемуся зверю не должен идти урон'); break; } }
}
ok(flips <= 2, 'зверь вернулся один раз, без дёрганья (смен состояния: ' + flips + ')');
ok(!m.ret && Math.hypot(m.x - m.homeX, m.y - m.homeY) < 200, 'зверь дошёл домой');
ok(m.hp === hp0 || m.hp > 0, 'зверь жив и здоров');
p.level = m.level; p.x = m.homeX + 100; p.y = m.homeY;
for (let i = 0; i < 100 && !m.target; i++) w.step(0.1);
ok(m.target === p.id || m.ret, 'дома зверь снова может напасть');
console.log(fails ? 'Есть провалы: ' + fails : 'Все проверки пройдены'); process.exit(fails ? 1 : 0);
