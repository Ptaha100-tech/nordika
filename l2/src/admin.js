'use strict';
/* Админ-панель «Мира Рассвета»: бан, выдача вещей и адены, уровень, объявления, копии данных.
   Ключ владельца: в admin.json лежит только его хэш (тот же ключ, что и у панели прежней игры). */
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const cfg = require('./config');
const store = require('./store');
const X = require('./content');
const D = require('./data');
const makeBackup = require('./backup');
const { Writer, S } = require('./proto');

module.exports = function makeAdmin(game, send, body, limited, ipOf) {
  let key = null;
  for (const p of [path.join(__dirname, '..', 'admin.json'), path.join(__dirname, 'admin.json')]) { try { key = JSON.parse(fs.readFileSync(p, 'utf8')); break; } catch (e) { /* нет файла */ } }
  const sessions = new Map(), SESSION_MS = 12 * 3600 * 1000, recent = [];
  const LOG = path.join(cfg.dataDir, 'admin.log');
  const backup = makeBackup(cfg.dataDir, () => store.flush());
  backup.start();
  const world = game.world;
  const audit = what => { const l = { t: Date.now(), what }; recent.unshift(l); if (recent.length > 40) recent.pop(); try { fs.appendFileSync(LOG, JSON.stringify(l) + '\n'); } catch (e) { /* не критично */ } };
  const checkKey = k => { if (!key || typeof k !== 'string' || k.length < 16 || k.length > 80) return false; return crypto.timingSafeEqual(crypto.scryptSync(k, key.salt, 32), Buffer.from(key.hash, 'hex')); };
  const authed = req => { const m = /^Bearer ([0-9a-f]{48})$/.exec(req.headers['authorization'] || ''); if (!m) return false; const u = sessions.get(m[1]); if (!u) return false; if (u < Date.now()) { sessions.delete(m[1]); return false; } return true; };
  const db = () => store.raw();
  const sessOf = c => world.byName.get(c.name.toLowerCase()) || null;
  const row = c => { const a = store.account(c.account), cl = c.clanId && db().clans[c.clanId]; const mu = (db().mutes || {})[c.id] || 0; return { id: c.id, name: c.name, account: c.account, level: c.level, cls: c.cls, prof: c.prof || 0, adena: c.adena || 0, online: sessOf(c) ? 1 : 0, banned: a && a.banned ? (a.banReason || 'да') : '', muted: mu > Date.now() ? mu : 0, clan: cl ? cl.name : '' }; };

  function act(b) {
    const c = store.charById(b.id | 0); if (!c) return { error: 'Нет такого персонажа' };
    const s = sessOf(c), e = s && s.ent, a = store.account(c.account);
    const n = Math.floor(Number(b.n) || 0);
    switch (b.act) {
      case 'adena': c.adena = Math.max(0, (c.adena || 0) + n); if (s) world.sendInv(s); audit('Адена ' + n + ' → ' + c.name); break;
      case 'item': {
        const T = X.ITEMS[b.t | 0]; if (!T) return { error: 'Нет такого предмета' };
        const cnt = Math.max(1, Math.min(1000, n || 1)); if (!world.addItem(c, b.t | 0, cnt)) return { error: 'В сумке нет места' };
        if (s) world.sendInv(s); audit('Предмет ' + T.name + ' ×' + cnt + ' → ' + c.name); break;
      }
      case 'level': {
        const L = Math.max(1, Math.min(D.MAX_LEVEL, n)); c.level = L; c.exp = D.expFor(L);
        if (e) { e.level = L; e.exp = c.exp; world.recalc(e); e.hp = e.maxHp; e.mp = e.maxMp; s.send(world.userInfo(e)); world.tell(e, world.statusPacket(e)); world.sendSkills(s); }
        audit('Уровень ' + L + ' → ' + c.name); break;
      }
      case 'ban': if (!a) return { error: 'Нет аккаунта' }; a.banned = true; a.banReason = String(b.reason || 'нарушение правил').slice(0, 120); store.save(); if (s) { s.send(new Writer(S.KICK).str('Аккаунт заблокирован').done()); setTimeout(() => s.close(), 300); } audit('Бан ' + c.account + ' (' + c.name + '): ' + a.banReason); break;
      case 'unban': if (!a) return { error: 'Нет аккаунта' }; a.banned = false; delete a.banReason; audit('Разбан ' + c.account); break;
      case 'kick': if (s) s.close(); audit('Кик ' + c.name); break;
      case 'mute': db().mutes = db().mutes || {}; db().mutes[c.id] = Date.now() + Math.max(1, Math.min(10080, n || 60)) * 60000; audit('Мут ' + c.name + ' на ' + (n || 60) + ' мин'); break;
      case 'delemblem': { const k = c.clanId && db().clans[c.clanId]; if (!k) return { error: 'Игрок не в клане' }; delete k.emblem; world.emblemBroadcast(k.id); audit('Убран значок клана «' + k.name + '»'); break; }
      case 'unmute': if (db().mutes) delete db().mutes[c.id]; audit('Снят мут ' + c.name); break;
      case 'town': { const t = D.WORLD.towns.find(x => x.id === (b.town | 0)); if (!t) return { error: 'Нет такого селения' }; c.x = t.x; c.y = t.y + 60; if (e) world.teleportTo(e, c.x, c.y); audit('Перенос ' + c.name + ' в ' + t.name); break; }
      default: return { error: 'Неизвестное действие' };
    }
    store.save(); return { ok: true, player: row(c) };
  }

  return async function handle(req, res, url) {
    const ip = ipOf(req);
    if (!key) return send(res, 503, { error: 'Админ-панель не настроена: нет файла admin.json.' });
    if (req.method === 'POST' && url === '/api/admin/login') {
      if (limited('adm:' + ip, 6, 600000)) return send(res, 429, { error: 'Слишком много попыток. Подождите 10 минут.' });
      let b; try { b = JSON.parse(await body(req, 4096) || '{}'); } catch (e) { return send(res, 400, { error: 'Неверный запрос' }); }
      if (!checkKey(String(b.key || '').trim())) { audit('Неудачная попытка входа с ' + ip); return send(res, 401, { error: 'Неверный ключ.' }); }
      const tok = crypto.randomBytes(24).toString('hex'); sessions.set(tok, Date.now() + SESSION_MS); audit('Вход в панель с ' + ip);
      return send(res, 200, { token: tok });
    }
    if (!authed(req)) return send(res, 401, { error: 'Нужно войти.' });
    const q = new URL(req.url, 'http://x').searchParams;
    if (req.method === 'GET' && url === '/api/admin/overview') {
      const chars = Object.values(db().chars);
      return send(res, 200, { accounts: Object.keys(db().accounts).length, chars: chars.length, online: world.online(), clans: Object.keys(db().clans || {}).length,
        banned: Object.values(db().accounts).filter(a => a.banned).length, load: game.stats(), top: chars.sort((a, b) => b.level - a.level || b.exp - a.exp).slice(0, 10).map(row), log: recent, backups: backup.list().slice(0, 5), backupErr: backup.err(),
        items: Object.keys(X.ITEMS).map(k => ({ t: +k, name: X.ITEMS[k].name })), towns: D.WORLD.towns.map(t => ({ id: t.id, name: t.name })) });
    }
    if (req.method === 'GET' && url === '/api/admin/players') {
      const s = String(q.get('q') || '').toLowerCase().trim();
      const list = Object.values(db().chars).filter(c => !s || c.name.toLowerCase().includes(s) || c.account.includes(s)).sort((a, b) => (sessOf(b) ? 1 : 0) - (sessOf(a) ? 1 : 0) || b.level - a.level).slice(0, 50);
      return send(res, 200, { players: list.map(row) });
    }
    if (req.method === 'GET' && url === '/api/admin/player') {
      const c = store.charById(q.get('id') | 0); if (!c) return send(res, 404, { error: 'Нет такого персонажа' });
      return send(res, 200, { player: row(c), items: (c.items || []).map(i => ({ t: i.t, n: i.n, eq: i.eq ? 1 : 0, name: (X.ITEMS[i.t] || {}).name || '?' })) });
    }
    if (req.method === 'GET' && url === '/api/admin/backup/download') {
      const l = backup.list(); if (!l.length) return send(res, 404, { error: 'Копий нет' });
      const f = backup.file(l[0].name); res.writeHead(200, { 'Content-Type': 'application/gzip', 'Content-Disposition': 'attachment; filename="' + l[0].name + '"' }); return fs.createReadStream(f).pipe(res);
    }
    if (req.method === 'POST') {
      let b; try { b = JSON.parse(await body(req, 4096) || '{}'); } catch (e) { return send(res, 400, { error: 'Неверный запрос' }); }
      if (url === '/api/admin/act') { const r = act(b); return send(res, r.error ? 400 : 200, r); }
      if (url === '/api/admin/announce') { const t = String(b.text || '').trim().slice(0, 200); if (!t) return send(res, 400, { error: 'Пустое сообщение' }); for (const s of world.players.values()) world.sysmsg(s, '[Объявление] ' + t); audit('Объявление: ' + t); return send(res, 200, { ok: true, sent: world.online() }); }
      if (url === '/api/admin/siege') {
        const id = b.id | 0;
        if (b.cmd === 'start') { if (!world.siegeStart(id)) return send(res, 400, { error: 'Осада уже идёт или замка нет' }); audit('Осада: начало, замок ' + id); return send(res, 200, { ok: true }); }
        if (b.cmd === 'stop') { if (!world.siegeEnd()) return send(res, 400, { error: 'Сейчас нет осады' }); audit('Осада: завершена вручную'); return send(res, 200, { ok: true }); }
        if (b.cmd === 'reset') { world.castleState(id).owner = 0; require('./store').save(); world.siegePush(); audit('Замок ' + id + ' освобождён'); return send(res, 200, { ok: true }); }
        return send(res, 400, { error: 'Неизвестная команда' });
      }
      if (url === '/api/admin/backup') return backup.make((err, name) => send(res, err ? 500 : 200, err ? { error: err.message } : { ok: true, name }));
    }
    return send(res, 404, { error: 'Нет такого запроса' });
  };
};
