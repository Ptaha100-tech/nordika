'use strict';
/* Игровой сервер: соединения (WebSocket и TCP), сессии, вызовы мира. */
const net = require('net');
const crypto = require('crypto');
const { Reader, Writer, Framer, C, S } = require('./proto');
const WS = require('./ws');
const store = require('./store');
const D = require('./data');
const cfg = require('./config');
const { World } = require('./world');

const world = new World();
const tokens = new Map();      // токен входа -> { login, exp }
const sessions = new Map();    // login -> сессия
let total = 0;

function issueToken(login) { const t = crypto.randomBytes(24).toString('hex'); tokens.set(t, { login, exp: Date.now() + cfg.tokenTtlMs }); return t; }
setInterval(() => { const n = Date.now(); for (const [t, v] of tokens) if (v.exp < n) tokens.delete(t); }, 30000).unref();

function newSession(rawSend, rawClose, addr) {
  const s = { id: ++total, addr, state: 'new', login: '', ent: null, known: new Set(), last: Date.now(), n: 0, nAt: Date.now(), closed: false, char: null };
  s.send = buf => { if (!s.closed) rawSend(buf); };
  s.close = () => { if (s.closed) return; s.closed = true; try { rawClose(); } catch (e) { /* уже закрыт */ } end(s); };
  return s;
}
function end(s) { if (s.ent) world.leave(s); if (s.login && sessions.get(s.login) === s) sessions.delete(s.login); }
const kick = (s, why) => { s.send(new Writer(S.KICK).str(why).done()); setTimeout(() => s.close(), 50); };
function charList(s) {
  const cs = store.charsOf(s.login), w = new Writer(S.CHAR_LIST).u8(cs.length);
  for (const c of cs) w.i32(c.id).str(c.name).u8(c.race).u8(c.cls).u8(c.sex).i32(c.level).i64(c.exp);
  s.send(w.done());
}

function handle(s, buf) {
  const now = Date.now(); s.last = now;
  if (now - s.nAt > 1000) { s.nAt = now; s.n = 0; }
  if (++s.n > 80) return kick(s, 'Слишком много запросов');
  const r = new Reader(buf), op = r.u8();
  if (s.state === 'new') {
    if (op !== C.AUTH) return kick(s, 'Нужна авторизация');
    const key = r.str(64), t = tokens.get(key);
    if (!t || t.exp < now) return kick(s, 'Сессия входа устарела, войдите заново');
    tokens.delete(key);
    const acc = store.account(t.login); if (!acc || acc.banned) return kick(s, 'Аккаунт недоступен');
    const old = sessions.get(t.login); if (old) { kick(old, 'Вход с другого устройства'); old.login = ''; if (old.ent) world.leave(old); }
    s.login = t.login; s.state = 'chars'; sessions.set(s.login, s);
    s.send(new Writer(S.AUTH_OK).i32(s.id).i64(now).done()); charList(s); return;
  }
  if (op === C.PING) { s.send(new Writer(S.PONG).i32(r.i32()).i64(now).i32(world.online()).done()); return; }
  if (op === C.LOGOUT) { s.close(); return; }
  if (s.state === 'chars') {
    if (op === C.CHAR_LIST) return charList(s);
    if (op === C.CHAR_CREATE) {
      const name = r.str(20), race = r.u8(), cls = r.u8(), sex = r.u8();
      const fail = m => s.send(new Writer(S.CHAR_CREATE_FAIL).str(m).done());
      if (!store.okName(name)) return fail('Имя: 3–14 букв или цифр, первая буква обязательно');
      if (race > 4 || cls > 1 || sex > 1) return fail('Неверные параметры');
      if (store.charsOf(s.login).length >= 7) return fail('Максимум 7 персонажей');
      if (store.nameTaken(name)) return fail('Такое имя уже занято');
      const st = D.statsOf(race, cls, 1);
      store.addChar(s.login, { name, race, cls, sex, level: 1, exp: 0, sp: 0, x: D.WORLD.spawn.x + Math.round(Math.random() * 80 - 40), y: D.WORLD.spawn.y + Math.round(Math.random() * 80 - 40), hp: st.maxHp, mp: st.maxMp, created: now });
      s.send(new Writer(S.CHAR_CREATE_OK).done()); return charList(s);
    }
    if (op === C.CHAR_DELETE) { store.delChar(s.login, r.i32()); return charList(s); }
    if (op === C.CHAR_SELECT) {
      const c = store.charById(r.i32()); if (!c || c.account !== s.login) return kick(s, 'Нет такого персонажа');
      s.char = c; s.send(new Writer(S.CHAR_SELECTED).i32(c.id).done()); return;
    }
    if (op === C.ENTER) {
      if (!s.char) return;
      if (world.online() >= cfg.maxPlayers) return kick(s, 'Сервер переполнен');
      if (world.byName.has(s.char.name.toLowerCase())) return kick(s, 'Персонаж уже в мире');
      s.state = 'world'; world.join(s, s.char); return;
    }
    return;
  }
  if (s.state !== 'world') return;
  switch (op) {
    case C.MOVE: world.moveTo(s, r.f32(), r.f32()); break;
    case C.STOP: world.stop(s); break;
    case C.TARGET: world.setTarget(s, r.i32()); break;
    case C.ATTACK: world.attack(s, r.i32()); break;
    case C.CHAT: { const ch = r.u8(), text = r.str(200), to = ch === 3 ? r.str(20) : ''; world.chat(s, ch, text, to); break; }
    case C.RESTART: world.restart(s); break;
    case C.SKILL: world.skill(s, r.i32()); break;
    case C.USE_ITEM: world.useItem(s, r.i32()); break;
    case C.BUY: world.buy(s, r.i32(), r.i32(), r.i32()); break;
    case C.SELL: world.sell(s, r.i32(), r.i32()); break;
    case C.NPC: world.npcOpen(s, r.i32()); break;
    case C.QUEST: world.questAction(s, r.i32(), r.i32(), r.u8()); break;
    case C.CLAN: { const act = r.u8(); world.clanAction(s, act, r.str(200)); break; }
    case C.TRADE: { const act = r.u8(); world.tradeAction(s, act, r.str(1500)); break; }
    case C.PROF: world.chooseProf(s, r.i32(), r.u8()); break;
    case C.PARTY: world.partyAction(s, r.u8(), r.str(24)); break;
    case C.TELEPORT: world.teleport(s, r.i32(), r.i32()); break;
  }
}
const safeHandle = (s, buf) => { try { handle(s, buf); } catch (e) { kick(s, 'Ошибка пакета'); } };

function startTcp(port) {
  const srv = net.createServer(sock => {
    sock.setNoDelay(true);
    const fr = new Framer(), s = newSession(b => sock.write(b), () => sock.destroy(), sock.remoteAddress);
    sock.on('data', d => { try { for (const f of fr.push(d)) safeHandle(s, f); } catch (e) { s.close(); } });
    sock.on('close', () => s.close()); sock.on('error', () => s.close());
  });
  srv.listen(port, () => console.log('Игровой TCP: порт ' + port));
  return srv;
}
function acceptWs(req, socket) {
  if (!WS.accept(req, socket)) return;
  socket.setNoDelay(true);
  const fr = new Framer(), s = newSession(b => socket.write(WS.frame(2, b)), () => socket.destroy(), socket.remoteAddress);
  const push = WS.reader(socket, m => { try { for (const f of fr.push(m)) safeHandle(s, f); } catch (e) { s.close(); } }, () => s.close());
  socket.on('data', push); socket.on('close', () => s.close()); socket.on('error', () => s.close());
}
function start() {
  setInterval(() => { try { world.step(cfg.tickMs / 1000); } catch (e) { console.error('мир:', e); } }, cfg.tickMs).unref();
  setInterval(() => { const n = Date.now(); for (const s of [...sessions.values()]) if (n - s.last > 60000) kick(s, 'Нет связи'); }, 10000).unref();
  setInterval(() => { try { world.partyTick(); world.tradeTick(); } catch (e) { console.error('группа:', e); } }, 1500).unref();
}
module.exports = { start, startTcp, acceptWs, issueToken, world, online: () => world.online() };
