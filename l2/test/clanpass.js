'use strict';
/* Клановые умения и пассивки замков: очки за убийства, обучение только у предводителя, прибавка к характеристикам, замок. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2cp-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), store = require(src + 'store');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.statusPacket = () => Buffer.alloc(1); w.tell = () => {}; w.userInfo = () => Buffer.alloc(1);
let id = 1; const db = store.raw(); db.clans = db.clans || {}; db.chars = db.chars || {};
function mk(name, lvl, clanId) {
  const sess = { send() {} };
  const char = { id: id, name, race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: lvl, quests: {}, clanId: clanId || 0, buffs: {} };
  const e = { id: id++, type: 0, name, level: lvl, exp: 0, sp: 0, dead: false, char, sess, hp: 100, maxHp: 100, mp: 1, x: 6000, y: 6000, party: null };
  sess.ent = e; w.players.set(e.id, sess); w.ents.set(e.id, e); db.chars[char.id] = char; w.byName.set(name.toLowerCase(), sess); return e;
}
const L = mk('Лидер', 30, 1), M = mk('Член', 30, 1);
db.clans[1] = { id: 1, name: 'Волки', leader: L.char.id, members: [L.char.id, M.char.id], created: 0 };
w.recalc(M); const hp0 = M.maxHp, pd0 = M.st.pdef;
// очки за убийства
const mob = { level: 30 }; w.giveExp(M, { exp: 10, level: 30 }, 1); ok(db.clans[1].pts >= 6, 'убийство приносит очки клана: ' + db.clans[1].pts);
// обучение
w.clanLearn(M.sess, 1); ok(!(db.clans[1].sk && db.clans[1].sk[1]), 'рядовой член учить не может');
db.clans[1].pts = 100; w.clanLearn(L.sess, 1); ok(!(db.clans[1].sk && db.clans[1].sk[1]), 'без нужных очков не выучить');
db.clans[1].pts = 5000; w.clanLearn(L.sess, 1); ok(db.clans[1].sk[1] === 1 && db.clans[1].pts === 4800, 'первый уровень за 200 очков');
w.recalc(M); ok(M.maxHp > hp0, 'здоровье члена клана выросло: ' + hp0 + ' → ' + M.maxHp);
w.clanLearn(L.sess, 1); w.clanLearn(L.sess, 1); ok(db.clans[1].sk[1] === 2, 'клан 1 уровня учит только до 2 (потолок = уровень клана + 1)');
w.clanLearn(L.sess, 3); w.recalc(M); ok(M.st.pdef > pd0, 'защита выросла');
const pk = w.clanPacket(db.clans[1], L.char.id); ok(/"skills":\[/.test(pk.toString('utf16le') + pk.toString('utf8')) || pk.length > 200, 'в окне клана приходит список умений');
// замок
const cs = X.CASTLES[0]; w.castleOfClan = id2 => (id2 === 1 ? cs : null); w.recalc(M);
const hp1 = M.maxHp; ok(M.mod.pdef >= 0.04 + 0.02 && M.mod.exp >= 0.04, 'пассивка замка даёт защиту и опыт: ' + JSON.stringify({ pdef: M.mod.pdef, exp: M.mod.exp }));
const out = mk('Чужой', 30, 0); w.recalc(out); ok(!(out.mod.exp > 0), 'чужим пассивки не достаются'); void hp1;
process.exit(fails ? 1 : 0);
