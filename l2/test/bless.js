'use strict';
/* Проверка подземелья, цепочки заданий и умения «Благословение». */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2bl-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), D = require(src + 'data');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {}; w.broadcast = t => msgs.push(t);
let id = 1;
function mk(name, x, y, lvl) {
  const sess = { send() {}, known: new Set() };
  const char = { id: id, name, race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: lvl, quests: {}, hp: 1, mp: 1, exp: 0, sp: 0 };
  const e = w.makePlayer(sess, char); e.id = 1000 + id++; sess.ent = e; e.x = x; e.y = y; e.level = lvl; w.players.set(e.id, sess); w.ents.set(e.id, e); w.recalc(e); e.hp = e.maxHp; e.mp = e.maxMp; return e;
}
const A = mk('A', X.DUNGEON.x1 + 1300, 250, 60), B = mk('B', X.DUNGEON.x1 + 1320, 260, 60), C = mk('C', X.DUNGEON.x1 + 1340, 240, 60);
const priest = [...w.ents.values()].find(n => n.type === 2 && n.npc.tpl === 21);
const gateOut = [...w.ents.values()].find(n => n.type === 2 && n.npc.kind === 'gate' && n.npc.dg === 4 && !n.npc.dun), gateIn = [...w.ents.values()].find(n => n.type === 2 && n.npc.kind === 'gate' && n.npc.dg === 4 && n.npc.dun);
ok(priest && gateOut && gateIn, 'в городе жрица и хранитель врат, в подземелье врата выхода');
ok(X.inDungeon({ x: X.DUNGEON.x1 + 1000, y: 250 }) && !X.inDungeon(X.DUNGEON.exit) && !D.inSafe({ x: X.DUNGEON.x1 + 1000, y: 250 }), 'подземелье — отдельная комната вне городов');
const boss = [...w.ents.values()].find(m => m.type === 1 && m.tpl === 29), kn = [...w.ents.values()].filter(m => m.type === 1 && X.inDungeon(m)).length;
ok(boss && boss.boss && X.inDungeon(boss) && kn >= 19, 'Хранитель и ' + (kn - 1) + ' его стражей внутри');
// цепочка
const give = (e, qid) => { A.char; const d = X.QUESTS.find(q => q.id === qid); e.char.quests[qid] = { n: 0, s: 0 }; return d; };
const go = (e, q) => { const m = [...w.ents.values()].find(x => x.type === 1 && x.tpl === q.mob); for (let i = 0; i < q.need; i++) w.onKill(e, m, true); };
for (const q of [30, 31, 32]) { const d = X.QUESTS.find(x => x.id === q); give(A, q); go(A, d); }
ok(X.QUESTS.filter(q => q.giver === 21).length === 4, 'цепочка из четырёх заданий');
ok(w.questOffers(C.char, 60, 21).map(o => o.id).join() === '30', 'без предыдущих заданий открыто только первое');
// босс: A и B в группе, C рядом без группы
w.partyCreate ? 0 : 0;
const party = { leader: A, members: [A, B] }; A.party = party; B.party = party;
for (const q of [33]) { give(A, q); give(B, q); }
A.char.quests[30] = A.char.quests[31] = A.char.quests[32] = { n: 99, s: 2 }; B.char.quests[30] = B.char.quests[31] = B.char.quests[32] = { n: 99, s: 2 };
C.char.quests[33] = { n: 0, s: 0 };
boss.hp = 1; boss.dead = false; w.strike(A, boss, { mult: 50 });
ok(boss.dead, 'Хранитель убит');
ok(A.char.quests[33].s === 1 && B.char.quests[33].s === 1, 'задание засчитано и убийце, и члену группы');
ok(C.char.quests[33].s === 0, 'чужому игроку без группы не засчитано');
// сдача
const q33 = X.QUESTS.find(q => q.id === 33);
w.nearNpc = () => priest; for (const p of [A, B]) { p.x = priest.x; p.y = priest.y; w.questAction(p.sess, priest.id, 33, 1); }
ok(A.char.blessKnown && B.char.blessKnown && !C.char.blessKnown, 'умение «Благословение» получили оба из группы');
ok(w.skillsOf(A).some(s => s.id === 40) && !w.skillsOf(C).some(s => s.id === 40), 'оно появилось в списке умений');
// каст
const sk = X.SKILLS.find(s => s.id === 40); A.x = 7300; A.y = 250; B.x = 7320; B.y = 260; A.sess.known.add(B.id); A.mp = A.maxMp;
A.target = B.id; w.skill(A.sess, 40);
ok(B.char.bless > Date.now() + 3000000 && !(A.char.bless > Date.now()), 'можно благословить другого героя');
A.cds = {}; A.target = 0; w.skill(A.sess, 40); ok(A.char.bless > Date.now(), 'можно благословить себя');
// смерть
B.char.buffs = { 1: Date.now() + 99999, 2: Date.now() + 99999 }; w.recalc(B); B.dead = false; w.die(B, boss);
ok(Object.keys(B.char.buffs).length === 2 && !(B.char.bless > 0), 'смерть с благословением: баффы целы, благословение исчезло');
B.dead = false; w.die(B, boss); ok(Object.keys(B.char.buffs).length === 0, 'второй раз без благословения баффы пропадают');
// врата
const E = mk('E', gateOut.x, gateOut.y, 39); w.nearNpc = (s, nid, k) => (k === 'gate' ? (s.ent === E && !E.inside ? gateOut : gateIn) : null); const tp = []; w.teleportTo = (e, x, y) => { e.x = x; e.y = y; tp.push(1); };
w.gateAction(E.sess, gateOut.id, 1); ok(!X.inDungeon(E), 'ниже 40 уровня не пускают');
E.level = 40; w.gateAction(E.sess, gateOut.id, 1); ok(X.inDungeon(E), 'с 40 уровня вход в подземелье работает');
E.inside = true; w.gateAction(E.sess, gateIn.id, 2); ok(!X.inDungeon(E) && D.inSafe(E), 'выход возвращает в Ледяную Гавань');
// стены
const F = mk('F', X.DUNGEON.x1 + 200, 250, 50); F.speed = 100; F.dx = X.DUNGEON.x1 - 1000; F.dy = 250; F.moving = true; for (let i = 0; i < 40; i++) w.step(0.1);
ok(X.inDungeon(F) && F.x > X.DUNGEON.x1, 'за стены подземелья выйти нельзя');
const G = mk('G', 6050, 250, 50); G.speed = 100; G.dx = 7000; G.dy = 250; G.moving = true; for (let i = 0; i < 40; i++) w.step(0.1);
ok(!X.inDungeon(G), 'и войти снаружи без врат нельзя');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
