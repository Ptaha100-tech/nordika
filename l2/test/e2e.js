'use strict';
/* Сквозная проверка: запускает сервер и проходит весь путь клиента: регистрация, вход, персонаж, мир, бой, чат, WebSocket. */
const { spawn } = require('child_process'), net = require('net'), http = require('http'), crypto = require('crypto'), fs = require('fs'), os = require('os'), path = require('path');
const { Writer, Reader, Framer, C, S } = require('../src/proto');
const X = require('../src/content');
const WSL = require('../src/ws');

const HP = 38080, GP = 37777, data = fs.mkdtempSync(path.join(os.tmpdir(), 'l2e2e-')), upd = path.join(data, 'upd');
fs.mkdirSync(upd); fs.writeFileSync(path.join(upd, 'a.bin'), Buffer.alloc(5000, 7));
const env = Object.assign({}, process.env, { HTTP_PORT: HP, GAME_PORT: GP, DATA_DIR: data, UPDATES_DIR: upd, WEB_DIR: path.join(__dirname, '..', 'web'), RATE_XP: 10 });
const srv = spawn(process.execPath, [path.join(__dirname, '..', 'src', 'index.js')], { env, stdio: ['ignore', 'pipe', 'inherit'] });
let fails = 0; const ok = (c, m) => { console.log((c ? '  ok  ' : ' FAIL ') + m); if (!c) fails++; };
const sleep = ms => new Promise(r => setTimeout(r, ms));
const req = (m, p, b, h = {}) => new Promise((res, rej) => {
  const r = http.request({ host: '127.0.0.1', port: HP, path: p, method: m, headers: Object.assign({ 'Content-Type': 'application/json' }, h) }, x => {
    const ch = []; x.on('data', d => ch.push(d)); x.on('end', () => res({ code: x.statusCode, h: x.headers, body: Buffer.concat(ch) }));
  }); r.on('error', rej); if (b) r.write(JSON.stringify(b)); r.end();
});
const J = r => JSON.parse(r.body.toString());

/* клиент: TCP или WebSocket, одинаковый разбор пакетов */
function client(kind) {
  const c = { got: [], ents: new Map(), fr: new Framer(65535), kind, json: {} };
  const feed = buf => { for (const f of c.fr.push(buf)) { const r = new Reader(f), op = r.u8(); c.got.push({ op, r, raw: f }); c.on(op, r); } };
  c.on = (op, r) => {
    if (op === S.SPAWN) { const id = r.i32(), type = r.u8(), tpl = r.i32(), name = r.str(), x = r.f32(), y = r.f32(); c.ents.set(id, { id, type, tpl, name, x, y }); }
    else if (op === S.DESPAWN) c.ents.delete(r.i32());
    else if (op === S.USER_INFO) { c.me = { id: r.i32(), name: r.str() }; r.u8(); r.u8(); r.u8(); c.me.level = r.i32(); }
    else if (op === S.EXP) { c.exp = { level: r.i32(), exp: r.i64() }; }
    else if (op === S.CHAT) { const ch = r.u8(); r.i32(); c.chat = { ch, name: r.str(), text: r.str() }; }
    else if (op === S.ATTACK) c.hits = (c.hits || 0) + 1;
    else if (op === S.KICK) c.kick = r.str();
    else if (op === S.SYSMSG) c.sys = r.str();
    else if ([S.INV, S.ITEMDEF, S.QUESTS, S.NPC, S.SKILLS, S.PARTY, S.TRADE, S.CLAN].includes(op)) c.json[op] = JSON.parse(r.str(60000));
  };
  c.has = op => c.got.some(g => g.op === op);
  c.wait = async (op, ms = 4000) => { const t = Date.now(); while (Date.now() - t < ms) { if (c.has(op)) return true; await sleep(30); } return false; };
  c.clear = () => { c.got = []; };
  c.connect = () => new Promise((res, rej) => {
    if (kind === 'tcp') { c.sock = net.connect(GP, '127.0.0.1', res); c.sock.on('data', feed); c.send = b => c.sock.write(b); }
    else {
      c.sock = net.connect(HP, '127.0.0.1');
      c.sock.on('connect', () => c.sock.write('GET /ws HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: ' + crypto.randomBytes(16).toString('base64') + '\r\nSec-WebSocket-Version: 13\r\n\r\n'));
      let upgraded = false, rest = Buffer.alloc(0), push;
      c.sock.on('data', d => {
        if (!upgraded) { const s = Buffer.concat([rest, d]); const i = s.indexOf('\r\n\r\n'); if (i < 0) { rest = s; return; } upgraded = true; if (!/101/.test(s.toString('latin1', 0, 20))) return rej(new Error('нет 101')); res(); d = s.subarray(i + 4); if (!d.length) return; }
        // кадры сервера не маскированы
        rest = Buffer.concat([c.wsbuf || Buffer.alloc(0), d]); c.wsbuf = rest;
        for (;;) { const b = c.wsbuf; if (b.length < 2) break; let len = b[1] & 127, p = 2; if (len === 126) { if (b.length < 4) break; len = b.readUInt16BE(2); p = 4; } if (b.length < p + len) break; if ((b[0] & 15) === 2) feed(b.subarray(p, p + len)); c.wsbuf = b.subarray(p + len); }
      });
      c.send = buf => { const m = crypto.randomBytes(4), d = Buffer.from(buf); for (let i = 0; i < d.length; i++) d[i] ^= m[i & 3]; const h = d.length < 126 ? Buffer.from([0x82, 0x80 | d.length]) : Buffer.from([0x82, 0xFE, d.length >> 8, d.length & 255]); c.sock.write(Buffer.concat([h, m, d])); };
    }
  });
  c.close = () => c.sock.destroy();
  return c;
}
async function login(name) {
  await req('POST', '/api/register', { login: name, password: 'secret12' });
  const r = J(await req('POST', '/api/login', { login: name, password: 'secret12' }));
  return r.token;
}
async function enter(kind, login, charName, cls) {
  const token = await login_(login), c = client(kind); await c.connect();
  c.send(new Writer(C.AUTH).str(token).done()); ok(await c.wait(S.AUTH_OK), kind + ': вход принят'); await sleep(100); c.clear();
  c.send(new Writer(C.CHAR_CREATE).str(charName).u8(0).u8(cls).u8(0).done()); ok(await c.wait(S.CHAR_CREATE_OK), kind + ': персонаж создан');
  await c.wait(S.CHAR_LIST); const lst = c.got.filter(g => g.op === S.CHAR_LIST).pop(); lst.r.u8(); const id = lst.r.i32();
  c.send(new Writer(C.CHAR_SELECT).i32(id).done()); ok(await c.wait(S.CHAR_SELECTED), kind + ': персонаж выбран');
  c.send(new Writer(C.ENTER).done()); ok(await c.wait(S.USER_INFO), kind + ': вошёл в мир');
  return c;
}
const login_ = login;

(async () => {
  await sleep(1200);
  let r = J(await req('GET', '/api/status')); ok(r.online === 0 && r.rates === 'x10', 'статус сервера');
  r = J(await req('GET', '/api/manifest')); ok(r.files.length === 1 && r.files[0].size === 5000 && r.files[0].sha256.length === 64, 'манифест обновлений');
  const rg = await req('GET', '/updates/a.bin', null, { Range: 'bytes=10-19' }); ok(rg.code === 206 && rg.body.length === 10, 'докачка файла по Range');
  ok((await req('GET', '/updates/../src/config.js')).code !== 200, 'выход за папку обновлений закрыт');
  ok((await req('POST', '/api/login', { login: 'nobody', password: 'x' })).code === 401, 'неверный вход отклонён');
  ok((await req('POST', '/api/register', { login: 'a', password: '1' })).code === 400, 'короткий логин отклонён');
  ok((await req('POST', '/api/diag', { text: 'тест диагностики', device: 'test' })).code === 200, 'диагностика принята');
  ok((await req('GET', '/')).body.toString().includes('BloodMoon: Dark Side'), 'главная страница');
  { const pl = await req('GET', '/play'); ok(pl.code === 200 && /<canvas|godot|Godot/i.test(pl.body.toString()), 'игра открывается по /play');
    const tp = await req('GET', '/api/top'); ok(tp.code === 200 && Array.isArray(JSON.parse(tp.body.toString()).heroes), 'рейтинг для сайта /api/top');
    const im = await req('GET', '/img/cover-s.webp'); ok(im.code === 200 && im.body.length > 5000, 'картинки сайта отдаются');
    ok((await req('GET', '/robots.txt')).body.toString().includes('Sitemap'), 'robots.txt'); }

  const a = await enter('tcp', 'tcpuser', 'Рагнар', 0);
  const b = await enter('ws', 'wsuser', 'Элис', 1);
  await sleep(700);
  ok(a.ents.size > 0, 'игрок видит мир (существ: ' + a.ents.size + ')');
  ok([...a.ents.values()].some(e => e.name === 'Элис'), 'TCP-игрок видит WebSocket-игрока');
  a.send(new Writer(C.CHAT).u8(0).str('привет всем').done()); await b.wait(S.CHAT);
  ok(b.chat && b.chat.text === 'привет всем' && b.chat.name === 'Рагнар', 'чат между TCP и WebSocket');
  a.send(new Writer(C.PING).i32(123).done()); ok(await a.wait(S.PONG), 'пинг-понг');

  /* предметы, умения, жители деревни, задания */
  ok(a.json[S.ITEMDEF] && a.json[S.ITEMDEF].defs[1].name === 'Ржавый меч', 'описания предметов получены');
  const inv0 = a.json[S.INV]; ok(inv0 && inv0.items.some(i => i.t === 1 && i.e === 1) && inv0.items.some(i => i.t === 10 && i.e === 1) && inv0.items.some(i => i.t === 100 && i.n === 5), 'стартовое снаряжение надето, зелья выданы');
  ok(a.json[S.SKILLS].list.some(k => k.id === 1 && k.ok === 1) && b.json[S.SKILLS].list.some(k => k.id === 11 && k.ok === 1), 'умения классов выданы');
  const npcs = [...a.ents.values()].filter(e => e.type === 2); ok(npcs.length === 7, 'жители деревни и вывеска Neff видны: ' + npcs.length);
  const qn = npcs.find(e => e.name.includes('Ивар')), shop = npcs.find(e => e.name.includes('Борис'));
  a.send(new Writer(C.NPC).i32(qn.id).done()); ok(await a.wait(S.NPC), 'диалог старосты открылся');
  ok(a.json[S.NPC].quests[0].id === 300 && a.json[S.NPC].quests[0].state === 0 && a.json[S.NPC].quests.some(q => q.id === 1 && q.state === 0), 'первым идёт «Путь новичка», охота на волков тоже доступна');
  a.send(new Writer(C.QUEST).i32(qn.id).i32(1).u8(0).done()); await sleep(250);
  ok(a.json[S.QUESTS].list.length === 1 && a.json[S.QUESTS].list[0].n === 0, 'задание принято');
  a.send(new Writer(C.MOVE).f32(shop.x).f32(shop.y + 40).done()); await sleep(4500);
  delete a.json[S.NPC]; a.send(new Writer(C.NPC).i32(shop.id).done()); for (let i = 0; i < 40 && !(a.json[S.NPC] && a.json[S.NPC].kind === 'shop'); i++) await sleep(100); ok(a.json[S.NPC] && a.json[S.NPC].kind === 'shop' && a.json[S.NPC].stock.length >= 5, 'магазин открылся' + (a.sys ? ' (' + a.sys + ')' : ''));
  a.send(new Writer(C.BUY).i32(shop.id).i32(100).i32(1).done()); await sleep(200);
  ok(a.json[S.INV].adena === 0 && a.json[S.INV].items.find(i => i.t === 100).n === 5, 'без адены купить нельзя');
  a.clear(); a.send(new Writer(C.SKILL).i32(1).done()); await sleep(200); ok(a.sys === 'Выберите цель.', 'умение без цели не срабатывает');
  const swd = a.json[S.INV].items.find(i => i.t === 1); a.send(new Writer(C.USE_ITEM).i32(swd.u).done()); await sleep(200);
  ok(a.json[S.INV].items.find(i => i.t === 1).e === 0, 'оружие снимается');
  a.send(new Writer(C.USE_ITEM).i32(swd.u).done()); await sleep(200); ok(a.json[S.INV].items.find(i => i.t === 1).e === 1, 'оружие надевается');
  /* бой: идём к ближайшему волку и убиваем */
  const wolf = [...a.ents.values()].filter(e => e.type === 1 && e.tpl === 1).sort((p, q) => Math.hypot(p.x - X.TOWNS[0].x, p.y - X.TOWNS[0].y) - Math.hypot(q.x - X.TOWNS[0].x, q.y - X.TOWNS[0].y))[0];
  ok(!!wolf, 'волк найден');
  a.send(new Writer(C.MOVE).f32(wolf.x).f32(wolf.y).done());
  a.send(new Writer(C.ATTACK).i32(wolf.id).done());
  const t0 = Date.now(); while (!a.exp && Date.now() - t0 < 25000) await sleep(100);
  ok(a.hits > 0, 'удары идут (' + a.hits + ')'); ok(a.exp && a.exp.exp >= 10, 'опыт получен с множителем x10: ' + (a.exp && a.exp.exp));
  await sleep(300);
  const inv1 = a.json[S.INV]; ok(inv1.adena >= 6 && inv1.items.some(i => i.t === 200), 'добыча с волка: ' + inv1.adena + ' адены, шкура');
  ok(a.json[S.QUESTS].list[0].n === 1, 'прогресс задания учтён');
  a.send(new Writer(C.MOVE).f32(X.TOWNS[0].x + 30).f32(X.TOWNS[0].y - 10).done()); await sleep(16000);
  const skin = inv1.items.find(i => i.t === 200); a.send(new Writer(C.SELL).i32(skin.u).i32(skin.n).done()); await sleep(250);
  ok(a.json[S.INV].adena > inv1.adena && !a.json[S.INV].items.some(i => i.t === 200), 'шкура продана торговцу');
  const mst = npcs.find(e => e.name.includes('Горвин'));
  a.send(new Writer(C.NPC).i32(mst.id).done()); await sleep(250); ok(a.json[S.NPC].kind === 'master' && a.json[S.NPC].can === 0 && a.json[S.NPC].opts.length === 2, 'наставник предлагает две профессии воина');
  a.clear(); a.send(new Writer(C.PROF).i32(mst.id).u8(1).done()); await sleep(250); ok(/Нужен уровень 20/.test(a.sys || ''), 'до 20 уровня профессию не дают');
  const tp = [...a.ents.values()].find(e => e.name.includes('Проводник'));
  a.send(new Writer(C.MOVE).f32(tp.x + 20).f32(tp.y - 20).done()); await sleep(3500);
  a.send(new Writer(C.NPC).i32(tp.id).done()); await sleep(250); ok(a.json[S.NPC].kind === 'tp' && a.json[S.NPC].dests[0].id === 2, 'проводник предлагает Грозовой Перевал');
  a.clear(); a.send(new Writer(C.TELEPORT).i32(tp.id).i32(2).done()); await sleep(250); ok(/нужен уровень 12/.test(a.sys || ''), 'до 15 уровня в Перевал не пускают');
  a.send(new Writer(C.MOVE).f32(shop.x + 20).f32(shop.y + 20).done()); await sleep(3500);   // обратно к торговцу
  const pot0 = (a.json[S.INV].items.find(i => i.t === 100) || { n: 0 }).n;
  const ad0 = a.json[S.INV].adena;
  a.send(new Writer(C.BUY).i32(shop.id).i32(100).i32(1).done()); await sleep(600);
  const adn = a.json[S.INV].adena, pot = a.json[S.INV].items.find(i => i.t === 100).n;
  ok(pot === pot0 + (ad0 >= 30 ? 1 : 0), 'покупка зелья по адене (адены ' + ad0 + ', зелий было ' + pot0 + ', стало ' + pot + ')');
  ok(a.json[S.CLAN] && a.json[S.CLAN].has === 0, 'клановое состояние получено (клана нет)');
  a.clear(); a.send(new Writer(C.CLAN).u8(0).str('Волки').done()); await sleep(250); ok(/с 8 уровня/.test(a.sys || ''), 'клан до 8 уровня создать нельзя');
  /* обмен */
  b.clear(); a.send(new Writer(C.TRADE).u8(0).str('Элис').done()); await sleep(300);
  ok(b.got.some(g => g.op === S.TRADE_REQ), 'предложение обмена дошло');
  b.send(new Writer(C.TRADE).u8(1).str('').done()); await sleep(300);
  ok(a.json[S.TRADE] && a.json[S.TRADE].open === 1 && b.json[S.TRADE].with === 'Рагнар', 'окно обмена открылось у обоих');
  a.send(new Writer(C.TRADE).u8(4).str('').done()); b.send(new Writer(C.TRADE).u8(4).str('').done()); await sleep(300);
  ok(a.json[S.TRADE].open === 0, 'пустой обмен завершается');
  /* группа */
  b.clear(); a.send(new Writer(C.PARTY).u8(0).str('Элис').done()); await sleep(300);
  ok(b.got.some(g => g.op === S.PARTY_INVITE), 'приглашение в группу дошло');
  b.send(new Writer(C.PARTY).u8(1).str('').done()); await sleep(1800);
  const pa = a.json[S.PARTY], pb = b.json[S.PARTY];
  ok(pa && pa.members.length === 2 && pa.members[0].lead === 1, 'группа из двух, вожак — пригласивший');
  ok(pb && pb.members.length === 2, 'второй игрок видит группу');
  b.clear(); a.send(new Writer(C.CHAT).u8(0).str('/г привет группе').str('').done()); await sleep(300);
  ok(b.got.some(g => g.op === S.CHAT), 'сообщение группе дошло');
  b.send(new Writer(C.PARTY).u8(3).str('').done()); await sleep(1800);
  ok(a.json[S.PARTY].members.length === 0, 'после выхода второго группа распалась');
  a.close(); b.close(); await sleep(2000);
  { // подбор пароля: после 8 неверных попыток вход закрывается, даже с верным паролем
    await req('POST', '/api/register', { login: 'bruteforce1', password: 'rightpass1' });
    let last = 0; for (let i = 0; i < 10; i++) last = (await req('POST', '/api/login', { login: 'bruteforce1', password: 'wrong' + i })).code;
    ok(last === 429, 'подбор пароля останавливается (код ' + last + ')');
    ok((await req('POST', '/api/login', { login: 'bruteforce1', password: 'rightpass1' })).code === 429, 'верный пароль в паузе тоже не проходит');
    ok((await req('POST', '/api/login', { login: 'a_totally_other', password: 'x' })).code === 401, 'другим логинам пауза не мешает');
  }
  const st = J(await req('GET', '/api/status')); ok(st.online === 0, 'после выхода онлайн 0');
  /* персонаж сохранился */
  const db = JSON.parse(fs.readFileSync(path.join(data, 'db.json'), 'utf8').toString() || '{}'); void db;
  srv.kill(); await sleep(300);
  const db2 = JSON.parse(fs.readFileSync(path.join(data, 'db.json'), 'utf8'));
  const humans = Object.values(db2.chars).filter(c => !c.bot);
  ok(Object.values(db2.chars).filter(c => c.bot).length === 22 && Object.values(db2.accounts).filter(a => a.login.startsWith('bot:')).every(a => a.banned), 'боты созданы, зайти за них нельзя');
  ok(humans.length === 2 && humans.some(c => c.name === 'Рагнар' && c.exp >= 10), 'персонажи сохранены на диск');
  console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
})().catch(e => { console.error('ТЕСТ УПАЛ:', e); srv.kill(); process.exit(1); });
