'use strict';
/* Пассивные умения и окно «Персонаж». */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2pas-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), D = require(src + 'data'), { Reader, S } = require(src + 'proto');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {};
let id = 1;
function mk(name, cls, prof, lvl) {
  const got = []; const sess = { send(b) { got.push(b); }, got, known: new Set() };
  const char = { id, name, race: 0, cls, prof, adena: 5, items: [], nextUid: 1, level: lvl, quests: {}, hp: 1, mp: 1, exp: 0, sp: 0 };
  const e = w.makePlayer(sess, char); e.id = 1000 + id++; sess.ent = e; e.level = lvl; w.players.set(e.id, sess); w.ents.set(e.id, e); w.recalc(e); return e;
}
const pas = X.SKILLS.filter(k => k.kind === 'passive');
ok(pas.length >= 9 && pas.every(k => k.fx && k.desc && k.lvl), 'пассивные умения описаны (' + pas.length + ')');
ok(new Set(X.SKILLS.map(k => k.id)).size === X.SKILLS.length, 'номера умений не повторяются');
const A = mk('Воин9', 0, 0, 9), B = mk('Воин10', 0, 0, 10), C = mk('Воин20', 0, 0, 20);
ok(B.maxHp === Math.floor(D.statsOf(0, 0, 10).maxHp * 1.06), 'на 10 уровне «Закалка» даёт здоровье +6%');
ok(A.maxHp === D.statsOf(0, 0, 9).maxHp, 'до 10 уровня бонуса нет');
ok(C.st.patk > D.statsOf(0, 0, 20).patk * 1.05, 'на 20 уровне «Мастер оружия» поднимает физ. атаку');
const M = mk('Маг40', 1, 3, 40); ok(M.maxMp > D.statsOf(0, 1, 40).maxMp * 1.07 && !w.skillsOf(M).some(k => k.id === 50), 'у мага свои пассивные умения, воинских нет');
const m0 = msgs.length; w.skill(C.sess, 50); ok(msgs.length > m0 && /пассивное/.test(msgs[msgs.length - 1]), 'пассивное умение нельзя «применить»');
C.sess.got.length = 0; w.sendSkills(C.sess); const r = new Reader(C.sess.got[0].subarray(3)); const sk = JSON.parse(r.str(60000)).list;
ok(sk.some(k => k.id === 51 && k.kind === 'passive' && k.ok === 1) && sk.some(k => k.id === 1 && k.kind === 'dmg' && k.range === 50), 'в списке умений есть вид и дальность');
C.sess.got.length = 0; w.charInfo(C.sess); const q = new Reader(C.sess.got[0].subarray(3)); const ci = JSON.parse(q.str(60000));
ok(ci.name === 'Воин20' && ci.level === 20 && ci.maxHp === C.maxHp && ci.patk === Math.round(C.st.patk * 100) / 100 && ci.speed > 0 && ci.crit >= 0.08, 'окно «Персонаж» получает все показатели');
ok(ci.passives === 2, 'в окне «Персонаж» посчитаны пассивные умения (2)');
w.buffRefresh && true;
C.char.buffs = { 1: Date.now() + 60000 }; const bl = w.buffList(C.char); ok(bl[0].n === 'Сила титана' && /Физ/.test(bl[0].d), 'у баффов есть название и описание');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
