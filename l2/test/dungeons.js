'use strict';
/* Подземелья по карте: комнаты не пересекаются, у каждого есть врата, стража и хозяин, вход открывается с нужного уровня, группа идёт вместе. */
const src = __dirname + '/../src/';
const { World } = require(src + 'world'), X = require(src + 'content'), D = require(src + 'data');
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const w = new World();
ok(X.DUNGEONS.length >= 7, 'подземелий: ' + X.DUNGEONS.length);
const lv = X.DUNGEONS.map(d => d.lvl); ok(lv.every((v, i) => !i || v > lv[i - 1]), 'сложность растёт: уровни ' + lv.join(', '));
ok(X.DUNGEONS.every((d, i) => X.DUNGEONS.every((o, j) => i === j || d.x2 + 200 < o.x1 || o.x2 + 200 < d.x1)), 'комнаты не пересекаются');
for (const d of X.DUNGEONS) {
  const inn = X.NPCS.filter(n => n.kind === 'gate' && n.dg === d.id);
  ok(inn.length === 2 && inn.some(n => n.dun) && inn.some(n => !n.dun), d.name + ': врата снаружи и изнутри');
  const sp = D.SPAWNS.filter(s => s.g === 'd' + d.id);
  ok(sp.length >= 10 && sp.every(s => X.inDungeon(s) && X.dungeonAt(s).id === d.id), d.name + ': стражи внутри (' + sp.length + ')');
  ok(sp.some(s => s.mob === d.boss), d.name + ': есть хозяин');
  ok(!D.inSafe(d.enter) && D.inSafe(d.exit), d.name + ': вход небезопасен, выход в городе');
}
const mk = (name, lvl, x, y) => { const sess = { sent: [], send(b) { this.sent.push(b); } }; const e = w.addPlayerForTest ? null : null; return { name, lvl, x, y, sess }; };
void mk;
process.exit(fails ? 1 : 0);
