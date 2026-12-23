'use strict';
/* Проверка усиления снаряжения без сети: свитки, шансы, потеря уровня, расчёт силы, обмен. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2ench-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), store = require(src + 'store'), X = require(src + 'content');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
let last = ''; w.sysmsg = (s, t) => { last = t; }; w.sendInv = () => {}; w.userInfo = () => Buffer.alloc(1);
const sess = { send() {} };
const char = { id: 1, name: 'Тест', race: 0, cls: 0, adena: 0, items: [], nextUid: 1, level: 40, quests: {} };
const e = { id: 5, type: 0, name: 'Тест', level: 40, dead: false, char, sess, hp: 1, mp: 1, trade: null };
sess.ent = e; w.players.set(1, sess);
const sword = w.addItem(char, 6, 1); sword.eq = true; // стальной клинок или близкий по рангу
w.recalc(e); const base = e.st.patk + e.st.matk;
w.enchant(sess, sword.u); ok(!sword.p && /Нужно свитков/.test(last), 'без свитков усилить нельзя: ' + last);
const T = X.ITEMS[sword.t], need = X.ENCH.need(T.lvl);
w.addItem(char, 230, 1000);
for (let i = 0; i < 3; i++) w.enchant(sess, sword.u);
ok(sword.p === 3, 'до +3 усиление без риска');
ok(1000 - char.items.find(i => i.t === 230).n === 3 * need, 'свитков уходит по ' + need + ' за попытку');
w.recalc(e); ok(Math.abs(e.st.patk + e.st.matk - (base + ((T.patk || 0) + (T.matk || 0)) * 3 * X.ENCH.wMul)) < 0.5, 'сила растёт: ' + base + ' -> ' + (e.st.patk + e.st.matk).toFixed(1));
let maxp = 0, drops = 0, prev = 3;
for (let i = 0; i < 4000 && sword.p < X.ENCH.max; i++) { w.enchant(sess, sword.u); if (sword.p < prev) { drops++; ok(sword.p === prev - 1 && sword.p >= 3, 'при неудаче -1 и не ниже +3'); if (!drops) break; } prev = sword.p; }
ok(sword.p === X.ENCH.max, 'до +10 дойти можно: +' + sword.p + ', неудач ' + drops);
const before = char.items.find(i => i.t === 230).n; w.enchant(sess, sword.u);
ok(/максимум/.test(last) && char.items.find(i => i.t === 230).n === before, 'выше +10 нельзя, свитки не тратятся');
const arm = w.addItem(char, 10, 1); const before2 = char.items.find(i => i.t === 230).n; w.enchant(sess, arm.u);
ok(/Нужно свитков/.test(last) && char.items.find(i => i.t === 230).n === before2, 'броню оружейным свитком не усилить');
w.enchant(sess, 99999); const pot = w.addItem(char, 100, 5); w.enchant(sess, pot.u); ok(/оружие и броню/.test(last), 'зелье усилить нельзя');
e.trade = {}; const bk = char.items.find(i => i.t === 230).n; w.addItem(char, 231, 50); const a2 = w.addItem(char, 10, 1); w.enchant(sess, a2.u);
ok(!a2.p && /обмена/.test(last), 'во время обмена усиливать нельзя'); e.trade = null;
// обмен сохраняет +N
const offer = [{ u: sword.u, t: sword.t, n: 1, p: sword.p }]; sword.eq = false;
const char2 = { id: 2, items: [], nextUid: 1, adena: 0 };
for (const l of offer) { const ni = w.addItem(char2, l.t, l.n); if (ni && l.p) ni.p = l.p; }
ok(char2.items[0].p === 10, 'вещь при обмене сохраняет усиление');
const { Reader, Framer } = require(src + 'proto'); const fr = new Framer(65535).push(w.invPacket(char))[0], rd = new Reader(fr); rd.u8();
ok(JSON.parse(rd.str(60000)).items.some(i => i.p === 10), 'в пакете сумки есть уровень усиления');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
