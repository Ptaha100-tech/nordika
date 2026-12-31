'use strict';
/* Боты-герои: вход, охота, задания, разговор, обмен, честность. Время ускорено: мир крутится быстрее реального. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2bot-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
let T = 1.8e12; const realNow = Date.now; Date.now = () => T;
const { World } = require(src + 'world'), { Bots } = require(src + 'bots'), X = require(src + 'content'), D = require(src + 'data'), { Writer, S } = require(src + 'proto');
const talk = require(src + 'botchat');
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const w = new World(); const bots = new Bots(w); bots.now = () => T;
const log = []; const origChat = w.chat.bind(w); w.chat = (s, ch, t, to) => { if (s.bot) log.push({ who: s.ent.name, ch, t, to }); return origChat(s, ch, t, to); };
const NAMES = ['Vanguard', 'Onyx', 'Eclipse', 'Vermilion', 'Paragon', 'Spectre', 'Corvus', 'Orion'];
bots.start(NAMES);
ok(bots.count() === 8 && w.bots() === 8 && w.online() === 0, 'боты вошли в мир, онлайн людей = 0, ботов = 8');
ok([...w.players.values()].every(s => s.bot && s.ent.char.bot), 'у всех ботов стоит пометка');
ok(w.pvpFlags(bots.list[0].e) & 4, 'в пакете героя есть бит «бот»');
ok(store().accounts['bot:onyx'].banned, 'в бота нельзя зайти с паролем');
function store() { return require(src + 'store').raw(); }

// живой игрок
let hid = 70000; const inbox = [];
const hsess = { ip: '1.2.3.4', send: b => { inbox.push(b); }, close() {}, last: T };
const hchar = { id: hid, name: 'Игрок', account: 'x', race: 0, cls: 0, level: 12, exp: 0, sp: 0, adena: 5000, items: [], x: 8300, y: 9300, hp: 300, mp: 100, quests: {}, nextUid: 1 };
const he = w.join(hsess, hchar); ok(w.online() === 1, 'живой игрок считается отдельно: людей 1, ботов 8');
const say = (ch, text, to) => { T += 800; return w.chat(hsess, ch, text, to || ''); };
const run = sec => { for (let i = 0; i < sec * 10; i++) { T += 100; w.step(0.1); if (i % 5 === 0) bots.tick(); } };

// --- разговор: личное сообщение
hsess.lastChat = 0; say(3, 'привет, ты бот?', 'Onyx'); run(15);
const rep = log.filter(m => m.who === 'Onyx' && m.ch === 3 && m.to === 'Игрок');
ok(rep.length >= 1 && /бот/i.test(rep[0].t), 'на «ты бот?» бот честно отвечает: ' + (rep[0] && rep[0].t));
say(3, 'где лучше качаться?', 'Onyx'); run(15);
const rep2 = log.filter(m => m.who === 'Onyx' && m.ch === 3).map(m => m.t);
ok(rep2.length >= 2 && !/Скажи|какого/i.test(rep2[1]), 'уровень игрока бот видит сам и сразу советует: ' + rep2[1]);
const mm = talk.reply(bots.list[1], { who: 'Новичок', text: 'где фармить', ch: 0, lvl: 0 }); const mm2 = talk.reply(bots.list[1], { who: 'Новичок', text: 'мне 25', ch: 0, lvl: 0 }) || '';
ok(/уровен|уровня/i.test(mm) && mm2 && !/Скажи|какого/i.test(mm2), 'если уровень неизвестен, бот спрашивает и запоминает вопрос: ' + mm + ' → ' + mm2);
say(3, 'сколько стоит зелье здоровья', 'Corvus'); run(15);
ok(log.some(m => m.who === 'Corvus' && /90/.test(m.t)), 'отвечает ценой из игры');
const n0 = log.length; say(3, 'спасибо', 'Onyx'); run(15); ok(log.length > n0, 'отвечает на «спасибо»');
// не отвечает на то, что к нему не относится
const k0 = log.length; say(0, 'ой всё, пойду посплю'); run(10); ok(log.length - k0 <= 1, 'не лезет в разговор без повода');

// --- мир живёт: 12 минут
const lv0 = bots.list.map(b => b.e.level), pos0 = bots.list.map(b => [b.e.x, b.e.y]);
run(720);
const lv1 = bots.list.map(b => b.e.level);
console.log('  уровни:', lv1.join(' '), '| занятия:', [...new Set(bots.list.map(b => b.doing.split(' ')[0]))].join(', '));
ok(bots.list.some((b, i) => b.e.level > lv0[i]) , 'за 12 минут кто-то вырос в уровне');
ok(bots.list.some((b, i) => Math.hypot(b.e.x - pos0[i][0], b.e.y - pos0[i][1]) > 300), 'боты ходят по карте');
ok(bots.list.some(b => Object.keys(b.char.quests).length > 0), 'боты берут задания');
ok(bots.list.every(b => b.e.hp > 0 || b.e.dead), 'никто не завис с нулевым здоровьем');
ok(bots.list.some(b => b.char.exp > 0 || b.e.level > 1), 'опыт идёт');
const talkers = new Set(log.filter(m => m.ch === 0).map(m => m.who));
console.log('  реплики в местный чат от:', [...talkers].join(', ') || '-');
// ---- «разговор двух ботов» без людей: насильно ставим рядом и ждём
const A = bots.list[0], B = bots.list[1]; B.e.x = A.e.x + 100; B.e.y = A.e.y; A.nextAmbient = T; A.goal = { type: 'wait', until: T + 1e7, text: 'жду' }; B.goal = { type: 'wait', until: T + 1e7, text: 'жду' };
for (const x of [A, B]) { x.e.dead = false; x.e.hp = x.e.maxHp; x.deadAt = 0; x.e.target = 0; }
w.teleportTo(A.e, 8250, 9150); w.teleportTo(B.e, 8350, 9150); A.e.level = Math.max(A.e.level, 5);
const c0 = log.length; let dlg = [];
for (let k = 0; k < 14 && !(dlg.some(m => m.who === A.name) && dlg.some(m => m.who === B.name)); k++) { A.nextAmbient = T; run(40); dlg = log.slice(c0).filter(m => (m.who === A.name || m.who === B.name) && m.ch === 0); }
if (process.env.DBG) console.log('  A', A.e.dead, A.e.level, Math.round(A.e.x), Math.round(A.e.y), A.goal && A.goal.type, '| B', B.e.dead, B.e.level, Math.round(B.e.x), Math.round(B.e.y), B.name, '| все:', bots.list.map(o => o.name + ':' + Math.round(Math.hypot(o.e.x - A.e.x, o.e.y - A.e.y))).join(' '));
ok(dlg.some(m => m.who === A.name) && dlg.some(m => m.who === B.name), 'два бота рядом заговорили друг с другом: ' + dlg.slice(0, 4).map(m => m.who + ': ' + m.t).join(' / '));
ok(dlg.length <= 8, 'разговор не превращается в бесконечный спам: ' + dlg.length);

// --- обмен с игроком: бот продаёт зелья за адену
const seller = bots.list[3]; seller.e.dead = false; seller.e.hp = seller.e.maxHp; seller.deadAt = 0; w.teleportTo(seller.e, 8250, 9100); w.teleportTo(he, 8300, 9100); seller.goal = { type: 'wait', until: T + 1e7 };
w.addItem(seller.char, 101, 30); seller.e.trade = null; seller.deal = null; seller.nextAmbient = T + 1e9;
const a0 = he.char.adena; w.tradeAction(hsess, 0, seller.name); run(6);
w.tradeAction(hsess, 3, JSON.stringify({ items: [], adena: 450 })); run(8);
const tr = he.trade; ok(!!tr && tr.offer[seller.e.id].items.length > 0, 'бот сам выложил товар в ответ на адену');
const got = tr ? tr.offer[seller.e.id].items[0] : null;
if (tr) { w.tradeAction(hsess, 4, ''); run(8); }
if (process.env.DBG) console.log('  товар продавца:', JSON.stringify(seller.char.items.map(i => [i.t, i.n, !!i.eq])));
const pots = he.char.items.filter(i => X.ITEMS[i.t].use), worth = pots.reduce((x, i) => x + X.ITEMS[i.t].price * i.n, 0);
ok(!he.trade && pots.length && worth <= 450 && worth >= 360 && he.char.adena === a0 - 450, 'обмен прошёл: товар на ' + worth + ' адены за 450 (адена ' + he.char.adena + ')');

// --- смерть и воскрешение
const D1 = bots.list[5]; D1.goal = null; D1.e.hp = 0; w.die && w.die(D1.e, null); D1.e.dead = true; run(25);
ok(!D1.e.dead, 'погибший бот воскресает сам');
// --- нагрузка
const t0 = process.hrtime.bigint(); run(60); const ms = Number(process.hrtime.bigint() - t0) / 1e6 / 600;
console.log('  среднее время одного шага мира с ботами: ' + ms.toFixed(2) + ' мс'); ok(ms < 30, 'боты не тормозят сервер');
Date.now = realNow;
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
