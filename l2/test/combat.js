'use strict';
/* Проверка боя без сети: умения по площади, перезарядка зелий, штраф за уровень. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2combat-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), store = require(src + 'store'), X = require(src + 'content'), D = require(src + 'data');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.userInfo = () => Buffer.alloc(1);
let nid = 1;
function player(lvl, cls, x, y) {
  const char = { id: nid++, name: 'П' + nid, race: 0, cls, adena: 0, items: [], nextUid: 1, level: lvl, quests: {}, prof: 0 };
  const e = { id: 1000 + nid, type: 0, name: char.name, x, y, level: lvl, exp: 0, sp: 0, dead: false, char, hp: 5000, maxHp: 5000, mp: 5000, maxMp: 5000, cds: {}, buffUntil: 0, st: D.statsOf(0, cls, lvl), target: 0, combatUntil: 0 };
  e.st.atkSpd = e.st.atkSpd || 300; const sess = { ent: e, send() {}, known: new Set() }; e.sess = sess; w.players.set(e.id, sess); w.ents.set(e.id, e); return e;
}
function mob(lvl, x, y) {
  const m = D.MOBS.find(o => o.level === lvl) || D.MOBS[0];
  const e = { id: 5000 + nid++, type: 1, name: 'M', x, y, level: m.level, def: m.def, atk: m.atk, hp: 1e9, maxHp: 1e9, dead: false, target: 0, tpl: m.id, exp: 1 };
  w.ents.set(e.id, e); return e;
}
w.recalc = () => {}; w.tell = () => {}; w.statusPacket = () => Buffer.alloc(1); w.watchers = () => [];
const warr = player(20, 0, 1000, 1000); warr.st = D.statsOf(0, 0, 20);
const mobs = [mob(20, 1050, 1000), mob(20, 1000, 1100), mob(20, 1120, 1000), mob(20, 1300, 1000)];
warr.sess.known = new Set(mobs.map(m => m.id));
const sk4 = X.SKILLS.find(s => s.id === 4);
ok(sk4.aoe > 0 && sk4.at === 'self', '«Вихрь клинков» теперь по площади вокруг героя');
w.skill(warr.sess, 4);
const hit = mobs.map(m => m.hp < m.maxHp);
ok(hit[0] && hit[1] && hit[2] && !hit[3], 'задеты трое рядом, дальний (300) нет: ' + hit.join(','));
ok(warr.mp === 5000 - sk4.mp, 'мана списана один раз');
const before = mobs.map(m => m.hp); w.skill(warr.sess, 4); ok(mobs.every((m, i) => m.hp === before[i]), 'перезарядка работает');
const far = player(20, 0, 5000, 5000); far.sess.known = new Set(); w.skill(far.sess, 4);
ok(/нет врагов/i.test(msgs[msgs.length - 1]) && far.mp === 5000, 'без врагов рядом умение не тратится');
// маг: по цели и всем рядом
const mag = player(40, 1, 2000, 2000); mag.st = D.statsOf(0, 1, 40); mag.char.items = [];
const ms = [mob(40, 2300, 2000), mob(40, 2350, 2000), mob(40, 2700, 2000)]; mag.sess.known = new Set(ms.map(m => m.id)); mag.target = ms[0].id;
w.skill(mag.sess, 16);
ok(ms[0].hp < ms[0].maxHp && ms[1].hp < ms[1].maxHp && ms[2].hp === ms[2].maxHp, '«Ледяная буря» бьёт цель и соседей, дальний цел');
// зелья
const p = player(20, 0, 3000, 3000), hpP = w.addItem(p.char, 103, 5), mpP = w.addItem(p.char, 104, 5);
p.hp = 100; p.mp = 100; const pk = []; p.sess.send = b => pk.push(b);
w.useItem(p.sess, hpP.u); const h1 = p.hp; ok(h1 > 100, 'зелье здоровья лечит');
w.useItem(p.sess, hpP.u); ok(p.hp === h1 && hpP.n === 4, 'повторно сразу нельзя, зелье не тратится');
w.useItem(p.sess, mpP.u); ok(p.mp > 100, 'зелье маны работает независимо от здоровья');
p.sess.potAt.hp -= X.POT_CD.hp; w.useItem(p.sess, hpP.u); ok(hpP.n === 3, 'после перезарядки зелье снова пьётся');
// штраф за уровень
const lo = player(20, 0, 0, 0), strong = mob(36, 10, 0), same = mob(20, 20, 0), weak = mob(10, 30, 0);
ok(w.levelMod(lo, strong) < 0.3, 'слабый герой бьёт монстра +16 уровней на ' + Math.round(w.levelMod(lo, strong) * 100) + '% силы');
ok(w.levelMod(lo, same) === 1 && w.levelMod(lo, weak) === 1, 'при равных и низких уровнях штрафа нет');
ok(w.levelMod(strong, lo) > 1.5, 'монстр на 16 уровней выше бьёт на ' + Math.round(w.levelMod(strong, lo) * 100) + '%');
ok(w.levelMod(mob(22, 0, 0), lo) === 1, 'в пределах трёх уровней без штрафа');
// итоговое время боя: герой 20 против монстра 36 теперь заметно тяжелее
const B = require(src + 'balance'), m36 = D.MOBS.find(o => o.level === 36), s20 = B.player(D, 0, 20);
const dps = B.dps(D, 0, 20, m36.def) * w.levelMod(lo, strong); const ttk = m36.hp / dps;
const taken = (m36.atk * 70 / (s20.pdef + 20)) * w.levelMod(strong, lo) * (ttk / 2) / s20.maxHp;
ok(ttk > 120 && taken > 10, 'герой 20 ур. против монстра 36 ур.: бой ' + ttk.toFixed(0) + ' с, урон в ' + taken.toFixed(0) + ' раз больше его здоровья');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
