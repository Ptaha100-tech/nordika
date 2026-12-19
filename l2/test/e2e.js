'use strict';
/* Сквозная проверка: запускает сервер и проходит весь путь клиента: регистрация, вход, персонаж, мир, бой, чат, WebSocket. */
const { spawn } = require('child_process'), net = require('net'), http = require('http'), crypto = require('crypto'), fs = require('fs'), os = require('os'), path = require('path');
const { Writer, Reader, Framer, C, S } = require('../src/proto');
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
  const c = { got: [], ents: new Map(), fr: new Framer(), kind };
  const feed = buf => { for (const f of c.fr.push(buf)) { const r = new Reader(f), op = r.u8(); c.got.push({ op, r, raw: f }); c.on(op, r); } };
  c.on = (op, r) => {
    if (op === S.SPAWN) { const id = r.i32(), type = r.u8(), tpl = r.i32(), name = r.str(), x = r.f32(), y = r.f32(); c.ents.set(id, { id, type, tpl, name, x, y }); }
    else if (op === S.DESPAWN) c.ents.delete(r.i32());
    else if (op === S.USER_INFO) { c.me = { id: r.i32(), name: r.str() }; r.u8(); r.u8(); r.u8(); c.me.level = r.i32(); }
    else if (op === S.EXP) { c.exp = { level: r.i32(), exp: r.i64() }; }
    else if (op === S.CHAT) { const ch = r.u8(); r.i32(); c.chat = { ch, name: r.str(), text: r.str() }; }
    else if (op === S.ATTACK) c.hits = (c.hits || 0) + 1;
    else if (op === S.KICK) c.kick = r.str();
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
  c.send(new Writer(C.CHAR_CREATE).str(charName).u8(3).u8(cls).u8(0).done()); ok(await c.wait(S.CHAR_CREATE_OK), kind + ': персонаж создан');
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
  ok((await req('GET', '/')).body.toString().includes('Мир Рассвета'), 'главная страница');

  const a = await enter('tcp', 'tcpuser', 'Рагнар', 0);
  const b = await enter('ws', 'wsuser', 'Элис', 1);
  await sleep(700);
  ok(a.ents.size > 0, 'игрок видит мир (существ: ' + a.ents.size + ')');
  ok([...a.ents.values()].some(e => e.name === 'Элис'), 'TCP-игрок видит WebSocket-игрока');
  a.send(new Writer(C.CHAT).u8(0).str('привет всем').done()); await b.wait(S.CHAT);
  ok(b.chat && b.chat.text === 'привет всем' && b.chat.name === 'Рагнар', 'чат между TCP и WebSocket');
  a.send(new Writer(C.PING).i32(123).done()); ok(await a.wait(S.PONG), 'пинг-понг');

  /* бой: идём к ближайшему волку и убиваем */
  const wolf = [...a.ents.values()].filter(e => e.type === 1 && e.tpl === 1).sort((p, q) => Math.hypot(p.x - 2000, p.y - 2000) - Math.hypot(q.x - 2000, q.y - 2000))[0];
  ok(!!wolf, 'волк найден');
  a.send(new Writer(C.MOVE).f32(wolf.x).f32(wolf.y).done());
  a.send(new Writer(C.ATTACK).i32(wolf.id).done());
  const t0 = Date.now(); while (!a.exp && Date.now() - t0 < 25000) await sleep(100);
  ok(a.hits > 0, 'удары идут (' + a.hits + ')'); ok(a.exp && a.exp.exp >= 400, 'опыт получен с множителем x10: ' + (a.exp && a.exp.exp));
  a.close(); b.close(); await sleep(300);
  const st = J(await req('GET', '/api/status')); ok(st.online === 0, 'после выхода онлайн 0');
  /* персонаж сохранился */
  const db = JSON.parse(fs.readFileSync(path.join(data, 'db.json'), 'utf8').toString() || '{}'); void db;
  srv.kill(); await sleep(300);
  const db2 = JSON.parse(fs.readFileSync(path.join(data, 'db.json'), 'utf8'));
  ok(Object.values(db2.chars).length === 2 && Object.values(db2.chars).some(c => c.name === 'Рагнар' && c.exp >= 400), 'персонажи сохранены на диск');
  console.log(fails ? '\nПровалено: ' + fails : '\nВсе проверки пройдены'); process.exit(fails ? 1 : 0);
})().catch(e => { console.error('ТЕСТ УПАЛ:', e); srv.kill(); process.exit(1); });
