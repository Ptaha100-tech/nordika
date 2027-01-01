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
const allSess = new Set();     // все открытые соединения, в том числе без входа
let total = 0;
const perIp = new Map();       // ip -> число соединений
const MAX_PER_IP = 8;
const MAX_CONNS = +process.env.MAX_CONNS || 2000;            // всего открытых соединений
const MAX_WORLD_PER_IP = +process.env.MAX_WORLD_PER_IP || 5; // героев с одного адреса в мире одновременно
const CONN_PER_MIN = +process.env.CONN_PER_MIN || 40;        // новых соединений в минуту с одного адреса
const connHits = new Map();
setInterval(() => connHits.clear(), 120000).unref();
/** true — адрес слишком часто открывает соединения или сервер забит: соединение закрываем сразу */
function refuseConn(ip) {
  if (allSess.size >= MAX_CONNS) return true;
  const n = Date.now(), a = (connHits.get(ip) || []).filter(t => n - t < 60000); a.push(n); connHits.set(ip, a);
  return a.length > CONN_PER_MIN;
}
const flags = [];              // журнал подозрительного поведения (для админки)
const load = { ticks: 0, sum: 0, max: 0, slow: 0, ema: 0, since: Date.now() };
/** сервер тяжело дышит: новых героев в мир не пускаем, пока не отпустит */
const overloaded = () => load.ema > cfg.tickMs * 0.75;
function flag(s, why) {
  const n = s.ent ? s.ent.name : '';
  flags.unshift({ at: Date.now(), login: s.login || '', name: n, ip: s.ip || '', why });
  if (flags.length > 60) flags.pop();
}
// какие действия считаются «тяжёлыми» и сколько их можно в секунду
const HEAVY = new Set([C.BUY, C.SELL, C.NPC, C.QUEST, C.CLAN, C.TRADE, C.PROF, C.PARTY, C.TELEPORT, C.USE_ITEM, C.CASTLE, C.ENCHANT, C.DAILY, C.RANK, C.BUFF, C.GATE, C.EMBLEM_SET]);

function issueToken(login) { const t = crypto.randomBytes(24).toString('hex'); tokens.set(t, { login, exp: Date.now() + cfg.tokenTtlMs }); return t; }
setInterval(() => { const n = Date.now(); for (const [t, v] of tokens) if (v.exp < n) tokens.delete(t); }, 30000).unref();

function newSession(rawSend, rawClose, addr, ip) {
  const s = { id: ++total, addr, ip: ip || addr, heavy: 0, spam: 0, spamAt: Date.now(), born: Date.now(), state: 'new', login: '', ent: null, known: new Set(), last: Date.now(), n: 0, nAt: Date.now(), closed: false, char: null };
  // пакеты за один такт склеиваются в одну запись: так дешевле и для сервера, и для сети
  s.q = []; s.qn = 0;
  const flush = () => {
    s.flushing = false; if (s.closed || !s.q.length) return;
    const q = s.q; s.q = []; s.qn = 0;
    const wl = rawSend(q);
    if (wl > 4 * 1048576) { flag(s, 'клиент не успевает принимать данные'); s.close(); }
  };
  s.send = buf => { if (s.closed) return; s.q.push(buf); s.qn += buf.length; if (!s.flushing) { s.flushing = true; setImmediate(flush); } };
  s.close = () => { if (s.closed) return; s.closed = true; try { rawClose(); } catch (e) { /* уже закрыт */ } end(s); allSess.delete(s); const n = (perIp.get(s.ip) || 1) - 1; if (n > 0) perIp.set(s.ip, n); else perIp.delete(s.ip); };
  perIp.set(s.ip, (perIp.get(s.ip) || 0) + 1); allSess.add(s);
  return s;
}
function end(s) { if (s.ent) world.leave(s); if (s.login && sessions.get(s.login) === s) sessions.delete(s.login); }
const kick = (s, why) => { s.send(new Writer(S.KICK).str(why).done()); setTimeout(() => s.close(), 50); };
function charList(s) {
  const cs = store.charsOf(s.login), w = new Writer(S.CHAR_LIST).u8(cs.length);
  for (const c of cs) w.i32(c.id).str(c.name).u8(c.race).u8(c.cls).u8(c.sex).i32(c.level).i64(c.exp);
  // дополнение для экрана выбора героя: после всех записей, поэтому старые клиенты его просто не читают
  for (const c of cs) {
    const st = D.statsOf(c.race, c.cls, c.level), lo = D.expFor(c.level), hi = D.expFor(c.level + 1);
    const pm = c.level >= D.MAX_LEVEL ? 1000 : Math.max(0, Math.min(1000, Math.floor(((c.exp - lo) / Math.max(1, hi - lo)) * 1000)));
    w.i32(st.maxHp).i32(st.maxMp).i32(c.sp | 0).i32(c.kills | 0).i32(c.pkn | 0).i32(pm);
  }
  s.send(w.done());
}

function handle(s, buf) {
  const now = Date.now(); s.last = now;
  if (now - s.nAt > 1000) { s.nAt = now; s.n = 0; }
  if (++s.n > 80) return kick(s, 'Слишком много запросов');
  const r = new Reader(buf), op = r.u8();
  if (s.state === 'world') {
    // лёгкие лимиты по типам действий: лишнее молча отбрасываем, за упорство выгоняем
    if (now - s.hAt > 1000 || !s.hAt) { s.hAt = now; s.heavy = 0; s.mv = 0; s.sk = 0; }
    let over = false;
    if (HEAVY.has(op)) over = ++s.heavy > 8;
    else if (op === C.MOVE) over = ++s.mv > 25;
    else if (op === C.SKILL || op === C.ATTACK) over = ++s.sk > 12;
    if (over) {
      if (now - s.spamAt > 60000) { s.spamAt = now; s.spam = 0; }
      if (++s.spam === 30) flag(s, 'слишком частые действия (код ' + op + ')');
      if (s.spam > 200) return kick(s, 'Слишком много запросов');
      return;
    }
  }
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
  if (op === C.PING) { s.send(new Writer(S.PONG).i32(r.i32()).i64(now).i32(world.online()).i32(world.bots()).done()); return; }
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
      const st = D.statsOf(race, cls, 1), st0 = require('./content').startTown(race);   // у каждой расы свой стартовый город
      store.addChar(s.login, { name, race, cls, sex, level: 1, exp: 0, sp: 0, x: st0.x + Math.round(Math.random() * 100 - 50), y: st0.y + 40 + Math.round(Math.random() * 40 - 20), hp: st.maxHp, mp: st.maxMp, created: now });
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
      if (overloaded()) return kick(s, 'Сервер перегружен, зайдите через минуту');
      { let same = 0; for (const o of allSess) if (o !== s && o.ent && o.ip === s.ip) same++; if (same >= MAX_WORLD_PER_IP) { flag(s, 'много героев с одного адреса (' + (same + 1) + ')'); return kick(s, 'С вашего адреса в мире уже слишком много героев'); } }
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
    case C.DAILY: world.dailyOpen(s); break;
    case C.RANK: world.rankOpen(s); break;
    case C.PVP: { const a = r.u8(); if (a <= 1) world.pvpToggle(s, a); else if (a <= 4) world.duelAction(s, a, a === 2 ? r.i32() : 0); break; }
    case C.CHARINFO: world.charInfo(s); break;
    case C.EMBLEM: world.emblemSend(s, r.i32()); break;
    case C.EMBLEM_SET: world.emblemSet(s, r.str(1100)); break;
    case C.GATE: { const gid = r.i32(); world.gateAction(s, gid, r.u8()); break; }
    case C.BUFF: { const nid = r.i32(), act = r.u8(); world.buffAction(s, nid, act, r.i32()); break; }
    case C.ENCHANT: world.enchant(s, r.i32()); break;
    case C.BUY: world.buy(s, r.i32(), r.i32(), r.i32()); break;
    case C.SELL: world.sell(s, r.i32(), r.i32()); break;
    case C.NPC: world.npcOpen(s, r.i32()); break;
    case C.QUEST: world.questAction(s, r.i32(), r.i32(), r.u8()); break;
    case C.CLAN: { const act = r.u8(); world.clanAction(s, act, r.str(200)); break; }
    case C.CASTLE: { const act = r.u8(); world.castleAction(s, act, r.i32()); break; }
    case C.TRADE: { const act = r.u8(); world.tradeAction(s, act, r.str(1500)); break; }
    case C.PROF: world.chooseProf(s, r.i32(), r.u8()); break;
    case C.PARTY: world.partyAction(s, r.u8(), r.str(24)); break;
    case C.TELEPORT: world.teleport(s, r.i32(), r.i32()); break;
  }
}
const safeHandle = (s, buf) => { try { handle(s, buf); } catch (e) { if (process.env.L2DEBUG) console.error(e); kick(s, 'Ошибка пакета'); } };

function startTcp(port) {
  const srv = net.createServer(sock => {
    sock.setNoDelay(true);
    const ip = sock.remoteAddress;
    if ((perIp.get(ip) || 0) >= MAX_PER_IP || refuseConn(ip)) { sock.destroy(); return; }
    const fr = new Framer(), s = newSession(q => { sock.write(Buffer.concat(q)); return sock.writableLength; }, () => sock.destroy(), sock.remoteAddress, ip);
    sock.on('data', d => { try { for (const f of fr.push(d)) safeHandle(s, f); } catch (e) { s.close(); } });
    sock.on('close', () => s.close()); sock.on('error', () => s.close());
  });
  srv.listen(port, () => console.log('Игровой TCP: порт ' + port));
  return srv;
}
function acceptWs(req, socket) {
  if (!WS.accept(req, socket)) return;
  socket.setNoDelay(true);
  const xf = req.headers['x-forwarded-for'];
  const ip = (socket.remoteAddress === '127.0.0.1' && xf ? String(xf).split(',')[0].trim() : socket.remoteAddress) || '?';
  if ((perIp.get(ip) || 0) >= MAX_PER_IP || refuseConn(ip)) { socket.destroy(); return; }
  const fr = new Framer(), s = newSession(q => { socket.write(Buffer.concat(q.map(b => WS.frame(2, b)))); return socket.writableLength; }, () => socket.destroy(), socket.remoteAddress, ip);
  const push = WS.reader(socket, m => { try { for (const f of fr.push(m)) safeHandle(s, f); } catch (e) { s.close(); } }, () => s.close());
  socket.on('data', push); socket.on('close', () => s.close()); socket.on('error', () => s.close());
}
function start() {
  if (cfg.bots.length) {
    const { Bots } = require('./bots'); const bots = new Bots(world); module.exports.bots = bots;
    setTimeout(() => { try { bots.start(cfg.bots); } catch (e) { console.error('боты:', e); } }, 1500).unref();
    setInterval(() => { if (!overloaded()) try { bots.tick(); } catch (e) { console.error('боты:', e); } }, 500).unref();
  }
  setInterval(() => {
    const t0 = process.hrtime.bigint();
    try { world.step(cfg.tickMs / 1000); } catch (e) { console.error('мир:', e); }
    const ms = Number(process.hrtime.bigint() - t0) / 1e6;
    load.ema = load.ema * 0.9 + ms * 0.1; load.ticks++; load.sum += ms; if (ms > load.max) load.max = ms; if (ms > cfg.tickMs * 0.8) load.slow++;
  }, cfg.tickMs).unref();
  setInterval(() => { load.ticks = 0; load.sum = 0; load.max = 0; load.slow = 0; load.since = Date.now(); }, 300000).unref();
  setInterval(() => { const n = Date.now(); for (const s of [...sessions.values()]) if (n - s.last > 240000) kick(s, 'Нет связи'); }, 10000).unref();
  // соединения, которые не прислали вход, не должны висеть
  setInterval(() => { const n = Date.now(); for (const s of [...allSess]) if (s.state === 'new' && n - s.born > 15000) s.close(); else if (s.state !== 'new' && n - s.last > 300000) s.close(); }, 5000).unref();
  setInterval(() => { try { world.partyTick(); world.tradeTick(); } catch (e) { console.error('группа:', e); } }, 1500).unref();
}
world.flagFn = flag;
const stats = () => ({ overloaded: overloaded(), tickEma: Math.round(load.ema * 10) / 10, conns: allSess.size, ips: perIp.size, flags, tickAvg: load.ticks ? load.sum / load.ticks : 0, tickMax: load.max, slow: load.slow, ticks: load.ticks, mem: Math.round(process.memoryUsage().rss / 1048576), up: Math.round(process.uptime()), mobs: world.mobCount ? world.mobCount() : 0 });
module.exports = { _t: { newSession, handle, safeHandle, allSess, sessions, refuseConn, overloaded, load }, start, startTcp, acceptWs, issueToken, world, online: () => world.online(), stats };
