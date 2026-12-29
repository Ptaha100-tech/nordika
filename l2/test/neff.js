'use strict';
/* Вывеска «Neff»: нажатие даёт бафф скорости атаки на 15 минут, баффер его не продаёт, смерть снимает. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2nf-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), X = require(src + 'content'), B = require(src + 'buffs');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {};
const signs = [...w.ents.values()].filter(n => n.type === 2 && n.npc.kind === 'sign');
ok(signs.length === X.TOWNS.filter(t => t.start !== undefined).length, 'вывеска есть в каждом стартовом городе (' + signs.length + ')');
const sg = signs[0];
const sess = { send() {}, known: new Set() };
const char = { id: 1, name: 'Тест', race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: 5, quests: {}, hp: 1, mp: 1, exp: 0, sp: 0 };
const e = w.makePlayer(sess, char); e.id = 2001; sess.ent = e; e.x = sg.x; e.y = sg.y + 40; e.level = 5; w.players.set(e.id, sess); w.ents.set(e.id, e); w.recalc(e); e.hp = e.maxHp;
const base = e.atkSpd || (e.st && e.st.atkSpd) || 0;
const before = w.buffMods(char).atkSpd || 0;
w.npcOpen(sess, sg.id);
const left = char.buffs[25] - Date.now();
ok(left > 14.9 * 60000 && left <= 15 * 60000, 'бафф наложен на 15 минут');
ok(Math.abs((w.buffMods(char).atkSpd || 0) - before - 0.15) < 1e-9, 'скорость атаки +15%');
ok(msgs.some(m => /Neff/.test(m)), 'игрок получил сообщение');
const t1 = char.buffs[25]; char.buffs[25] -= 600000; w.npcOpen(sess, sg.id);
ok(char.buffs[25] >= t1 - 1000, 'повторное нажатие обновляет время');
// баффер не должен продавать этот бафф
const buffer = [...w.ents.values()].find(n => n.type === 2 && n.npc.kind === 'buff');
char.buffs = {}; e.x = buffer.x; e.y = buffer.y; char.adena = 1e6; w.buffAction(sess, buffer.id, 1, 25);
ok(!char.buffs[25], 'у баффера «Свет Neff» купить нельзя');
// слишком далеко — не работает
char.buffs = {}; e.x = sg.x + 5000; w.npcOpen(sess, sg.id);
ok(!char.buffs[25], 'издалека вывеска не срабатывает');
console.log(fails ? 'ПРОВАЛЕНО: ' + fails : 'Всё в порядке'); process.exit(fails ? 1 : 0);
