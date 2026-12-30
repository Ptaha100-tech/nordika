'use strict';
/* «Сломай сервер»: сыплем в игровой обработчик случайные и злые пакеты и смотрим,
   что сервер не падает, не ломает данные героя и не даёт заработать на купле-продаже. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2fuzz-'));
const path = require('path'), src = path.join(__dirname, '..', 'src') + '/';
const { Writer, C, S } = require(src + 'proto'), game = require(src + 'game'), store = require(src + 'store'), X = require(src + 'content');
const T = game._t, world = game.world;
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
let seed = +process.env.FUZZ_SEED || 12345; const rnd = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296;
const pick = a => a[Math.floor(rnd() * a.length)];
const body = w => w.done().subarray(2);

function login(name) {
  store.register(name, 'pass1234'); const s = T.newSession(() => 0, () => {}, '9.9.9.' + Math.floor(rnd() * 200), '9.9.9.' + Math.floor(rnd() * 200));
  T.handle(s, body(new Writer(C.AUTH).str(game.issueToken(name))));
  T.handle(s, body(new Writer(C.CHAR_CREATE).str('Fz' + name.slice(-4)).u8(0).u8(0).u8(0)));
  const c = store.charsOf(name)[0]; return { s, c };
}
function enter(name) {
  const { s, c } = login(name);
  c.level = 40; c.adena = 1000000; T.handle(s, body(new Writer(C.CHAR_SELECT).i32(c.id))); T.handle(s, body(new Writer(C.ENTER)));
  const t = X.startTown ? X.startTown(0) : { x: 8250, y: 9000 };
  return s;
}
let s = enter('fuzz1'); ok(s.state === 'world' && s.ent, 'герой вошёл в мир для проверки');
const e0 = s.ent, c0 = e0.char;
for (const t of [200, 201, 202, 220, 240, 346, 100, 101, 110, 320]) if (X.ITEMS[t]) world.addItem(c0, t, 5);
const startAdena = c0.adena;

const INTS = [0, 1, -1, 2, 5, 100, 1000, 99999, 2147483647, -2147483648, 65535, 4294967295 | 0, e0.id, 1, 2, 3, 200, 201, 500, 501, 600];
const FLTS = [0, -0, 1, -1, NaN, Infinity, -Infinity, 1e30, -1e30, 1e-30, 8250, 9000, 40000, -5];
const STR = () => { const n = Math.floor(rnd() * 30); let t = ''; for (let i = 0; i < n; i++) t += String.fromCharCode(pick([65, 66, 1099, 0x1F600, 10, 7, 32, 0xD800, 90, 47, 0x202E])); return t; };
const OPS = [...Object.values(C), ...Array.from({ length: 12 }, () => Math.floor(rnd() * 256))];
function frame() {
  if (rnd() < 0.2) { const n = Math.floor(rnd() * 40), b = Buffer.alloc(n + 1); for (let i = 0; i < b.length; i++) b[i] = Math.floor(rnd() * 256); b[0] = pick(OPS); return b; }
  const w = new Writer(pick(OPS)), k = 1 + Math.floor(rnd() * 6);
  for (let i = 0; i < k; i++) { const r = rnd(); if (r < .45) w.i32(pick(INTS)); else if (r < .6) w.u8(Math.floor(rnd() * 256)); else if (r < .75) w.f32(pick(FLTS)); else if (r < .9) w.str(STR()); else w.i64(pick(INTS)); }
  return body(w);
}
const SOFT = /короткий пакет|длинная строка|строка без конца|Offset|out of range/i, errs = new Map();
const world0 = { x: 0, y: 0 };
function sane() {
  const bad = [], walk = (o, p) => { if (typeof o === 'number') { if (!Number.isFinite(o)) bad.push(p); } else if (o && typeof o === 'object') for (const k of Object.keys(o)) walk(o[k], p + '.' + k); };
  walk(c0, 'char'); const E = s.ent || e0;
  for (const f of ['x', 'y', 'hp', 'mp', 'level', 'exp']) if (!Number.isFinite(E[f])) bad.push('ent.' + f);
  if (!Number.isInteger(c0.adena) || c0.adena < 0) bad.push('adena=' + c0.adena);
  for (const it of c0.items || []) { if (!X.ITEMS[it.t]) bad.push('предмет ' + it.t); if (!Number.isInteger(it.n) || it.n <= 0) bad.push('стопка ' + it.t + '=' + it.n); }
  if ((c0.honor | 0) < 0) bad.push('честь<0');
  return bad;
}
let kicks = 0, N = +process.env.FUZZ_N || 40000;
const t0 = Date.now();
for (let i = 0; i < N; i++) {
  if (s.closed || s.state !== 'world') { kicks++; s = enter('fuzz' + (kicks + 1)); }
  s.n = 0; s.heavy = 0; s.mv = 0; s.sk = 0; s.nAt = Date.now(); s.hAt = Date.now();     // лимиты частоты проверены отдельно
  const f = frame();
  try { T.handle(s, f); } catch (e) {
    if (!SOFT.test(e.message)) { const k = e.message + ' @ ' + String(e.stack).split('\n')[1]; const v = errs.get(k) || { n: 0, op: f[0] }; v.n++; errs.set(k, v); }
  }
  if (i % 25 === 0) { try { world.step(0.1); } catch (e) { const k = 'step: ' + e.message + ' @ ' + String(e.stack).split('\n')[1]; errs.set(k, { n: (errs.get(k) || { n: 0 }).n + 1, op: -1 }); } }
}
console.log('  пакетов: ' + N + ', за ' + ((Date.now() - t0) / 1000).toFixed(1) + ' с, сервер выгонял бойца ' + kicks + ' раз');
for (const [k, v] of errs) console.log(' ОШИБКА ×' + v.n + ' (оп. ' + (v.op >= 0 ? '0x' + v.op.toString(16) : 'такт') + '): ' + k);
ok(errs.size === 0, 'ни один злой пакет не вызвал ошибку внутри сервера');
const bad = sane(); ok(bad.length === 0, 'данные героя целы (без NaN, отрицательных денег и битых стопок)' + (bad.length ? ': ' + bad.slice(0, 5).join(', ') : ''));

// купля-продажа не должна приносить деньги
{
  const s2 = enter('fuzzeco'); const E = s2.ent, c = E.char; c.adena = 1000000;
  const shop = [...world.ents.values()].find(n => n.type === 2 && n.npc && n.npc.kind === 'shop' && !n.npc.cur);
  if (shop) {
    E.x = shop.x + 20; E.y = shop.y; const stock = shop.npc.stock, before = c.adena;
    for (let i = 0; i < 3000; i++) {
      s2.n = 0; s2.heavy = 0; s2.hAt = Date.now();
      const t = pick(stock), n = pick([1, 1, 2, 5, 100, 0, -1, 2147483647]);
      T.handle(s2, body(new Writer(C.BUY).i32(shop.id).i32(t).i32(n)));
      const it = c.items.find(x => x.t === t); if (it) { s2.heavy = 0; T.handle(s2, body(new Writer(C.SELL).i32(it.u).i32(pick([1, it.n, it.n + 5, 0, -1, 2147483647])))); }
    }
    ok(c.adena <= before, 'покупки и продажи в магазине не приносят адену: было ' + before + ', стало ' + c.adena);
    const b2 = []; for (const it of c.items) if (!Number.isInteger(it.n) || it.n <= 0) b2.push(it.t); ok(!b2.length, 'после торговли нет битых стопок');
  } else ok(false, 'торговец найден в мире');
}

// защита от потока соединений
{
  const ip = '7.7.7.7'; let refused = 0; for (let i = 0; i < 200; i++) if (T.refuseConn(ip)) refused++;
  ok(refused >= 150, 'поток соединений с одного адреса отсекается (' + refused + ' из 200)');
}
// несколько героев с одного адреса
{
  const ips = []; let kicked = 0;
  for (let i = 0; i < 8; i++) {
    const nm = 'multi' + i; store.register(nm, 'pass1234'); const t = T.newSession(() => 0, () => {}, '5.5.5.5', '5.5.5.5');
    T.handle(t, body(new Writer(C.AUTH).str(game.issueToken(nm)))); T.handle(t, body(new Writer(C.CHAR_CREATE).str('Mu' + 'abcdefgh'[i] + 'xyz').u8(0).u8(0).u8(0)));
    T.handle(t, body(new Writer(C.CHAR_SELECT).i32(store.charsOf(nm)[0].id))); T.handle(t, body(new Writer(C.ENTER))); if (t.state !== 'world') kicked++; ips.push(t);
  }
  ok(kicked >= 3, 'с одного адреса в мир пускают не больше пяти героев (отказано ' + kicked + ' из 8)');
}
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
