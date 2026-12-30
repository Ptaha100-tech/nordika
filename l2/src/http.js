'use strict';
/* HTTP: вход и регистрация, список серверов, манифест обновлений, файлы, диагностика, статика сайта, WebSocket. */
const http = require('http'), fs = require('fs'), path = require('path'), crypto = require('crypto');
const cfg = require('./config');
const store = require('./store');
const game = require('./game');

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm', '.apk': 'application/vnd.android.package-archive', '.pck': 'application/octet-stream', '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.xml': 'application/xml', '.txt': 'text/plain; charset=utf-8', '.svg': 'image/svg+xml',
  '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg', '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json', '.apk': 'application/vnd.android.package-archive' };
const VERSION = { game: '0.1.0', minApp: '0.1.0' };

const hits = new Map();   // ip -> [время обращений]
function limited(ip, max, windowMs) {
  const n = Date.now(), a = (hits.get(ip) || []).filter(t => n - t < windowMs); a.push(n); hits.set(ip, a); return a.length > max;
}
setInterval(() => hits.clear(), 10 * 60 * 1000).unref();
const ipOf = req => { const x = req.headers['x-forwarded-for']; return (req.socket.remoteAddress === '127.0.0.1' && x ? String(x).split(',')[0].trim() : req.socket.remoteAddress) || '?'; };

function send(res, code, obj) { const b = JSON.stringify(obj); res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'Access-Control-Allow-Origin': '*' }); res.end(b); }
function body(req, max = 65536) {
  return new Promise((ok, no) => {
    let n = 0; const ch = [];
    req.on('data', d => { n += d.length; if (n > max) { no(new Error('большой запрос')); req.destroy(); } else ch.push(d); });
    req.on('end', () => ok(Buffer.concat(ch).toString('utf8'))); req.on('error', no);
  });
}

/* манифест обновлений: список файлов с размерами и хэшем */
let manifest = { files: [], total: 0, at: 0 };
function scan(dir, base = '') {
  const out = [];
  let list = []; try { list = fs.readdirSync(dir, { withFileTypes: true }); } catch (e) { return out; }
  for (const d of list) {
    const p = path.join(dir, d.name), rel = base ? base + '/' + d.name : d.name;
    if (d.isDirectory()) out.push(...scan(p, rel));
    else if (d.isFile()) { const st = fs.statSync(p); out.push({ path: rel, size: st.size, mtime: Math.floor(st.mtimeMs), p }); }
  }
  return out;
}
const hashCache = new Map();
function buildManifest() {
  const files = scan(cfg.updatesDir).map(f => {
    const k = f.p + ':' + f.size + ':' + f.mtime; let h = hashCache.get(k);
    if (!h) { h = crypto.createHash('sha256').update(fs.readFileSync(f.p)).digest('hex'); hashCache.set(k, h); }
    return { path: f.path, size: f.size, sha256: h };
  }).sort((a, b) => a.path.localeCompare(b.path));
  manifest = { version: VERSION.game, files, total: files.reduce((a, f) => a + f.size, 0), at: Date.now() };
}

function serveFile(req, res, file, extra = {}) {
  fs.stat(file, (err, st) => {
    if (err || !st.isFile()) { res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' }); return res.end('Не найдено'); }
    const type = TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream';
    const h = Object.assign({ 'Content-Type': type, 'Accept-Ranges': 'bytes', 'Access-Control-Allow-Origin': '*' }, extra);
    h.ETag = 'W/"' + st.size + '-' + Math.floor(st.mtimeMs) + '"';
    if (req.headers['if-none-match'] === h.ETag) { res.writeHead(304, { ETag: h.ETag, 'Cache-Control': h['Cache-Control'] || 'no-cache' }); return res.end(); }
    const m = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
    if (m && (m[1] || m[2])) {
      let a = m[1] ? +m[1] : st.size - +m[2], b = m[1] && m[2] ? +m[2] : st.size - 1;
      if (a > b || a >= st.size) { res.writeHead(416, { 'Content-Range': 'bytes */' + st.size }); return res.end(); }
      b = Math.min(b, st.size - 1);
      res.writeHead(206, Object.assign(h, { 'Content-Range': 'bytes ' + a + '-' + b + '/' + st.size, 'Content-Length': b - a + 1 }));
      return fs.createReadStream(file, { start: a, end: b }).pipe(res);
    }
    res.writeHead(200, Object.assign(h, { 'Content-Length': st.size }));
    if (req.method === 'HEAD') return res.end();
    fs.createReadStream(file).pipe(res);
  });
}
const safeJoin = (root, rel) => { const p = path.normalize(path.join(root, decodeURIComponent(rel))); return p.startsWith(path.resolve(root)) ? p : null; };

function servers() {
  return [{ id: 1, name: cfg.serverName, host: cfg.gameHost, port: cfg.gamePort, ws: cfg.wsPath, online: game.online(), max: cfg.maxPlayers, rates: 'x' + cfg.rates.xp, status: 'online' }];
}

let adminHandle = null;
async function api(req, res, url) {
  const ip = ipOf(req);
  if (url.startsWith('/api/admin/')) { if (!adminHandle) adminHandle = require('./admin')(game, send, body, limited, ipOf); return adminHandle(req, res, url); }
  if (req.method === 'OPTIONS') { res.writeHead(204, { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'content-type', 'Access-Control-Allow-Methods': 'GET,POST' }); return res.end(); }
  if (url === '/api/status') return send(res, 200, { name: cfg.serverName, online: game.online(), max: cfg.maxPlayers, rates: 'x' + cfg.rates.xp, version: VERSION, servers: servers() });
  if (url === '/api/top') {
    if (req.method !== 'GET') return send(res, 405, { error: 'Только GET' });
    const R = game.world.rankData();
    return send(res, 200, { online: game.online(), total: R.total, heroes: R.top.slice(0, 10).map(h => ({ n: h.n, l: h.l, r: h.r, c: h.c, p: h.p, on: h.on })), pvp: R.warTop.slice(0, 10), clans: R.clans.slice(0, 5) });
  }
  if (url === '/api/manifest') { if (Date.now() - manifest.at > 60000) buildManifest(); return send(res, 200, manifest); }
  if (req.method !== 'POST') return send(res, 404, { error: 'Нет такого запроса' });
  let b; try { b = JSON.parse(await body(req, url === '/api/diag' ? 262144 : 4096) || '{}'); } catch (e) { return send(res, 400, { error: 'Неверный запрос' }); }
  if (url === '/api/register') {
    if (limited('r' + ip, 30, 3600000)) return send(res, 429, { error: 'Слишком много регистраций, попробуйте позже' });
    const r = store.register(b.login, b.password); if (r.err) return send(res, 400, { error: r.err });
    return send(res, 200, { ok: true, login: r.login });
  }
  if (url === '/api/login') {
    if (limited('l' + ip, 20, 60000)) return send(res, 429, { error: 'Слишком много попыток, подождите минуту' });
    const a = store.checkLogin(b.login, b.password);
    if (!a) return send(res, 401, { error: 'Неверный логин или пароль' });
    if (a.banned) return send(res, 403, { error: 'Аккаунт заблокирован' });
    return send(res, 200, { ok: true, login: a.login, token: game.issueToken(a.login), servers: servers(), version: VERSION });
  }
  if (url === '/api/diag') {
    if (limited('d' + ip, 6, 600000)) return send(res, 429, { error: 'Слишком часто' });
    const text = String(b.text || '').slice(0, 200000); if (!text) return send(res, 400, { error: 'Пусто' });
    const dir = path.join(cfg.dataDir, 'diag'); fs.mkdirSync(dir, { recursive: true });
    const id = new Date().toISOString().replace(/[:.]/g, '-') + '-' + crypto.randomBytes(3).toString('hex');
    fs.writeFileSync(path.join(dir, id + '.txt'), 'device: ' + String(b.device || '').slice(0, 200) + '\nlogin: ' + String(b.login || '').slice(0, 40) + '\n\n' + text);
    return send(res, 200, { ok: true, id });
  }
  return send(res, 404, { error: 'Нет такого запроса' });
}

function start() {
  buildManifest();
  const srv = http.createServer(async (req, res) => {
    try {
      const url = req.url.split('?')[0];
      if (url.startsWith('/api/')) return await api(req, res, url);
      if (url === '/sw.js') { res.writeHead(200, { 'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store' });
        return res.end("self.addEventListener('install',()=>self.skipWaiting());self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.map(x=>caches.delete(x)))).then(()=>self.registration.unregister())));"); }
      if (url.startsWith('/updates/')) { const f = safeJoin(cfg.updatesDir, url.slice(9)); return f ? serveFile(req, res, f, { 'Cache-Control': 'public, max-age=3600' }) : (res.writeHead(400), res.end()); }
      if (url === '/guide' || url === '/help') return serveFile(req, res, path.join(__dirname, 'guide.html'), { 'Cache-Control': 'no-cache' });
      if (url === '/admin') return serveFile(req, res, path.join(__dirname, 'admin.html'), { 'Cache-Control': 'no-store' });
      if (url === '/') return serveFile(req, res, path.join(cfg.siteDir, 'index.html'), { 'Cache-Control': 'no-cache' });
      if (url === '/play') return serveFile(req, res, path.join(cfg.webDir, 'index.html'), { 'Cache-Control': 'no-cache', 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' });
      if (url === '/mir-rassveta.apk') return serveFile(req, res, path.join(cfg.webDir, 'bloodmoon.apk'), { 'Cache-Control': 'no-cache' });
      { const sf = safeJoin(cfg.siteDir, url.slice(1)); if (sf && url !== '/index.html' && require('fs').existsSync(sf) && require('fs').statSync(sf).isFile()) return serveFile(req, res, sf, { 'Cache-Control': 'public, max-age=3600' }); }
      const rel = url.slice(1) || 'index.html';
      const f = safeJoin(cfg.webDir, rel); if (!f) { res.writeHead(400); return res.end(); }
      const big = /\.(wasm|pck)$/.test(f);
      return serveFile(req, res, f, { 'Cache-Control': 'no-cache', 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' });
    } catch (e) { try { res.writeHead(500); res.end(); } catch (x) { /* закрыто */ } }
  });
  srv.on('upgrade', (req, socket) => { if (req.url.split('?')[0] === cfg.wsPath) game.acceptWs(req, socket); else socket.destroy(); });
  srv.listen(cfg.httpPort, () => console.log('HTTP: порт ' + cfg.httpPort));
  return srv;
}
module.exports = { start };
