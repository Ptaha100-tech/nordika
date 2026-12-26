'use strict';
/* Значок клана 16×12: права, проверка картинки, рассылка, метка у ника. */
process.env.DATA_DIR = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'l2emb-'));
const src = require('path').join(__dirname, '..', 'src') + '/';
const { World } = require(src + 'world'), { Reader, S } = require(src + 'proto'), store = require(src + 'store');
const w = new World(); let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const msgs = []; w.sysmsg = (s, t) => msgs.push(t); w.sendInv = () => {}; w.tell = () => {};
let id = 1;
function mk(name) {
  const got = []; const sess = { send(b) { got.push(b); }, got };
  const char = { id, name, race: 0, cls: 0, adena: 100000, items: [], nextUid: 1, level: 30, quests: {} };
  store.raw().chars[id] = char;
  const e = { id: id++, type: 0, name, level: 30, dead: false, char, sess, hp: 1, maxHp: 1, x: 0, y: 0 };
  sess.ent = e; w.players.set(e.id, sess); w.ents.set(e.id, e); w.byName.set(name.toLowerCase(), sess); return sess;
}
const L = mk('Lead'), M = mk('Memb'), O = mk('Other');
const img = (fn) => { const b = Buffer.alloc(768); for (let i = 0; i < 192; i++) { const [r, g, bl, a] = fn(i); b[i * 4] = r; b[i * 4 + 1] = g; b[i * 4 + 2] = bl; b[i * 4 + 3] = a; } return b.toString('base64'); };
const good = img(i => (i % 2 ? [200, 30, 30, 255] : [0, 0, 0, 0]));
w.clanAction(L, 0, 'Рассвет'); const cl = store.raw().clans[L.ent.char.clanId];
ok(!!cl, 'клан создан');
M.clanInvite = { clan: cl.id, until: Date.now() + 9999 }; w.clanAction(M, 2, '');
ok(M.ent.char.clanId === cl.id, 'второй игрок вступил');
M.lastEmblem = 0; w.emblemSet(M, good); ok(!cl.emblem, 'простой участник значок поставить не может');
O.got.length = 0; w.emblemSet(L, good);
ok(!!cl.emblem, 'предводитель поставил значок');
ok(O.got.some(b => b[2] === S.EMBLEM), 'значок разослан всем в игре');
const pk = O.got.find(b => b[2] === S.EMBLEM); const r = new Reader(pk.subarray(3)); ok(r.i32() === cl.id && r.str(1100).length > 100, 'в пакете номер клана и картинка');
ok(Buffer.from(cl.emblem, 'base64').length === 768, 'хранится ровно 768 байт');
L.lastEmblem = 0; const bad = [ 'abc', Buffer.alloc(100).toString('base64'), Buffer.alloc(769).toString('base64'), 'x'.repeat(1200), '<script>' ];
const before = cl.emblem; for (const b of bad) { L.lastEmblem = 0; w.emblemSet(L, b); }
ok(cl.emblem === before, 'неверные картинки не принимаются (' + bad.length + ' вариантов)');
L.lastEmblem = Date.now(); w.emblemSet(L, good); ok(cl.emblem === before, 'слишком частая смена отклоняется (раз в 15 секунд)');
const px = Buffer.from(cl.emblem, 'base64'); ok(px[3] === 0 && px[0] === 0 && px[7] === 255, 'прозрачность только 0 или 255');
L.lastEmblem = 0; w.emblemSet(L, img(i => [i, i, i, 100])); ok(!cl.emblem, 'полностью прозрачная картинка убирает значок');
L.lastEmblem = 0; w.emblemSet(L, good);
O.got.length = 0; w.clanRemove(cl, M.ent.char.id, 'вышел из клана');
ok(O.got.some(b => b[2] === S.CLANTAG), 'при выходе из клана у ника пропадает значок (рассылка метки)');
const sp = w.spawnPacket(L.ent); const q = new Reader(sp.subarray(3)); q.i32(); q.u8(); q.i32(); q.str(); q.f32(); q.f32(); q.f32(); q.i32(); q.i32(); q.i32(); q.f32(); q.u8(); q.f32(); q.f32(); q.u8(); q.u8();
ok(q.i32() === cl.id, 'в пакете появления игрока есть номер клана');
console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
