'use strict';
/* Мир: сущности, движение, бой, монстры, опыт, чат. Сервер считает всё сам, клиент только показывает. */
const { Writer, S } = require('./proto');
const D = require('./data');
const cfg = require('./config');
const store = require('./store');
const X = require('./content');

const VIEW = 1500, CHAT_R = 1200, RESPAWN_MS = 15000, LEASH = 700, SAVE_MS = 30000;
const PVP_DMG = 0.55;
let nextId = 268500000;
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

/** множество «кого видит игрок»: заодно ведёт у каждого существа список тех, кто его видит */
class Known extends Set {
  constructor(world, sess) { super(); this.world = world; this.sess = sess; }
  add(id) { const e = this.world.ents.get(id); if (e) (e.seenBy || (e.seenBy = new Set())).add(this.sess); return super.add(id); }
  delete(id) { const e = this.world.ents.get(id); if (e && e.seenBy) e.seenBy.delete(this.sess); return super.delete(id); }
}
class World {
  constructor() {
    this.ents = new Map(); this.players = new Map(); this.byName = new Map();
    D.SPAWNS.forEach(s => this.spawnMob(s));
    this.spawnNpcs();
    this.t = 0; this.lastSave = Date.now();
  }
  spawnMob(sp) {
    const m = D.MOBS.find(x => x.id === sp.mob);
    const e = { id: nextId++, type: 1, tpl: m.id, name: sp.name || m.name, level: m.level, x: sp.x, y: sp.y, homeX: sp.x, homeY: sp.y, hx: 0, maxHp: m.hp, hp: m.hp,
      maxMp: 0, mp: 0, speed: m.spd, atk: m.atk, def: m.def, exp: m.exp, aggro: m.aggro, dead: false, dx: sp.x, dy: sp.y, moving: false, target: 0, atkAt: 0, respawnAt: 0 };
    if (m.boss) { e.boss = 1; if (m.dun) e.respawnMs = 5 * 60000; }
    this.ents.set(e.id, e); return e;
  }
  makePlayer(sess, c) {
    this.initChar(c);
    // карта стала единым материком (версия 2): герои со старыми координатами возвращаются в стартовый город своей расы
    if (c.wv !== 2) { c.wv = 2; const st0 = X.startTown(c.race || 0); c.x = st0.x + (Math.random() * 100 - 50); c.y = st0.y + 120; }
    const st = D.statsOf(c.race, c.cls, c.level);
    return { id: nextId++, type: 0, tpl: c.race * 10 + c.cls, name: c.name, level: c.level, x: c.x, y: c.y, hx: 0, maxHp: st.maxHp, hp: Math.min(c.hp || st.maxHp, st.maxHp),
      maxMp: st.maxMp, mp: Math.min(c.mp || st.maxMp, st.maxMp), speed: st.speed, st, dead: false, dx: c.x, dy: c.y, moving: false, target: 0, atkAt: 0, auto: false, combatUntil: 0, char: c, sess, exp: c.exp, sp: c.sp || 0, cds: {}, buffUntil: 0, buffMul: 1, queued: null };
  }
  spawnPacket(e) {
    return new Writer(S.SPAWN).i32(e.id).u8(e.type).i32(e.tpl).str(e.name).f32(e.x).f32(e.y).f32(e.hx).i32(e.level).i32(e.hp).i32(e.maxHp).f32(e.speed)
      .u8(e.moving ? 1 : 0).f32(e.dx).f32(e.dy).u8(e.dead ? 1 : 0).u8(this.pvpFlags(e)).i32(e.type === 0 && e.char ? (e.char.clanId | 0) : 0).done();
  }
  userInfo(e) {
    const c = e.char, st = e.st;
    return new Writer(S.USER_INFO).i32(e.id).str(e.name).u8(c.race).u8(c.cls).u8(c.sex).i32(e.level).i64(e.exp).i64(D.expFor(e.level)).i64(D.expFor(e.level + 1))
      .i32(e.sp).i32(e.hp).i32(e.maxHp).i32(e.mp).i32(e.maxMp).f32(st.patk).f32(st.pdef).f32(st.matk).f32(st.mdef).i32(st.atkSpd).f32(st.speed).f32(e.x).f32(e.y).u8(c.prof || 0).done();
  }
  statusPacket(e) { return new Writer(S.STATUS).i32(e.id).i32(e.hp).i32(e.maxHp).i32(e.mp).i32(e.maxMp).done(); }
  movePacket(e) { return new Writer(S.MOVE).i32(e.id).f32(e.x).f32(e.y).f32(e.dx).f32(e.dy).f32(e.speed).done(); }
  stopPacket(e) { return new Writer(S.STOP).i32(e.id).f32(e.x).f32(e.y).f32(e.hx).done(); }
  sysmsg(s, text) { s.send(new Writer(S.SYSMSG).str(text).done()); }
  watchers(e) { const out = e.seenBy ? [...e.seenBy] : []; if (e.type === 0 && e.sess && !out.includes(e.sess)) out.push(e.sess); return out; }
  tell(e, buf) { if (e.seenBy) for (const s of e.seenBy) s.send(buf); if (e.type === 0 && e.sess && !(e.seenBy && e.seenBy.has(e.sess))) e.sess.send(buf); }

  join(sess, c) {
    const e = this.makePlayer(sess, c);
    sess.ent = e; sess.known = new Known(this, sess);
    this.ents.set(e.id, e); this.players.set(e.id, sess); this.byName.set(e.name.toLowerCase(), sess);
    this.recalc(e);
    sess.send(this.userInfo(e));
    this.sendAll(sess);
    this.refreshView(sess);
    this.buffPush(e); sess.send(this.pvpPacket(e)); if (e.char.karma > 0) this.sysmsg(sess, 'Вы всё ещё помечены как убийца. Убейте ещё монстров: ' + e.char.karma + '.');
    this.clanLogin(sess);
    sess.send(this.siegePacket());
    this.sysmsg(sess, 'Добро пожаловать в «' + cfg.serverName + '». Множитель опыта: x' + cfg.rates.xp);
    return e;
  }
  leave(sess) {
    const e = sess.ent; if (!e) return;
    for (const id of sess.known) { const t = this.ents.get(id); if (t && t.seenBy) t.seenBy.delete(sess); }
    if (e.duel) this.duelCancel(e, e.name + ' вышел из игры, дуэль отменена.');
    this.persist(e); if (e.party) this.partyLeave(e); if (e.trade) this.tradeEnd(e.trade, 'Игрок вышел, обмен отменён.'); const lc = this.clanOf(e); if (lc) setImmediate(() => this.clanPush(lc));
    this.ents.delete(e.id); this.players.delete(e.id); this.byName.delete(e.name.toLowerCase());
    for (const s of this.players.values()) if (s.known.delete(e.id)) s.send(new Writer(S.DESPAWN).i32(e.id).done());
    sess.ent = null;
  }
  persist(e) { const c = e.char; c.x = Math.round(e.x); c.y = Math.round(e.y); c.level = e.level; c.exp = e.exp; c.sp = e.sp; c.hp = e.hp; c.mp = e.mp; store.save(); }

  /** сетка 1500×1500: кто в какой клетке. Строится раз за тик, чтобы не перебирать всех на каждого игрока */
  buildGrid() {
    const g = new Map(), pg = new Map();
    for (const e of this.ents.values()) {
      if (e.dead) continue;
      const k = this.cell(e.x, e.y); (g.get(k) || g.set(k, []).get(k)).push(e);
      if (e.type === 0) (pg.get(k) || pg.set(k, []).get(k)).push(e);
    }
    this.grid = g; this.pgrid = pg;
  }
  cell(x, y) { return (Math.floor(x / VIEW) + 2) * 64 + Math.floor(y / VIEW) + 2; }
  /** существа из клеток вокруг точки (с запасом; точное расстояние проверяет вызывающий) */
  near(x, y, players) {
    const g = players ? this.pgrid : this.grid, out = [], cx = Math.floor(x / VIEW), cy = Math.floor(y / VIEW);
    if (!g) return out;
    for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) { const b = g.get((cx + i + 2) * 64 + cy + j + 2); if (b) for (const e of b) out.push(e); }
    return out;
  }
  refreshView(sess) {
    const me = sess.ent;
    if (!this.grid) this.buildGrid();
    for (const e of this.near(me.x, me.y)) {
      if (e === me || e.dead || sess.known.has(e.id) || dist(me, e) > VIEW) continue;
      sess.known.add(e.id); sess.send(this.spawnPacket(e));
    }
    for (const id of [...sess.known]) {
      const t = this.ents.get(id); if (!t) { sess.known.delete(id); continue; }
      if (t.dead || dist(me, t) > VIEW) { sess.known.delete(id); sess.send(new Writer(S.DESPAWN).i32(id).done()); }
    }
  }

  moveTo(sess, x, y) {
    const e = sess.ent; if (!e || e.dead || !isFinite(x) || !isFinite(y)) return;
    e.auto = false;
    this.startMove(e, Math.max(0, Math.min(D.WORLD.w, x)), Math.max(0, Math.min(D.WORLD.h, y)));
  }
  startMove(e, x, y) { e.dx = x; e.dy = y; e.moving = true; e.hx = Math.atan2(y - e.y, x - e.x); this.tell(e, this.movePacket(e)); }
  stop(sess) { const e = sess.ent; if (!e) return; e.moving = false; e.auto = false; this.tell(e, this.stopPacket(e)); }
  setTarget(sess, id) {
    const e = sess.ent; if (!e || e.dead) return;
    e.target = id && sess.known.has(id) ? id : 0;
    sess.send(new Writer(S.TARGET).i32(e.target).done());
  }
  attack(sess, id) {
    const e = sess.ent; if (!e || e.dead) return;
    const t = this.ents.get(id);
    if (!t || t === e || t.dead || !sess.known.has(id)) return;
    if (t.type === 0 && !this.pvpOk(e, t)) { this.sysmsg(sess, this.pvpWhy(e, t)); return; }
    if (t.type === 2) { this.sysmsg(sess, 'С ним лучше поговорить.'); return; }
    e.target = id; e.auto = true;
    sess.send(new Writer(S.TARGET).i32(id).done());
  }
  restart(sess) {
    const e = sess.ent; if (!e || !e.dead) return;
    e.dead = false; e.hp = Math.ceil(e.maxHp * 0.5); e.mp = Math.ceil(e.maxMp * 0.5); e.target = 0; e.auto = false; e.moving = false;
    const tw = D.nearestTown(e);
    e.x = tw.x + (Math.random() * 100 - 50); e.y = tw.y + (Math.random() * 100 - 50); e.dx = e.x; e.dy = e.y;
    sess.send(new Writer(S.TELEPORT).i32(e.id).f32(e.x).f32(e.y).done());
    sess.send(this.userInfo(e)); this.refreshView(sess); this.tell(e, this.spawnPacket(e)); this.tell(e, this.statusPacket(e));
  }
  chat(sess, ch, text, to) {
    const e = sess.ent; if (!e) return;
    text = String(text || '').replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, 160); if (!text) return;
    const now = Date.now(); if (now - (sess.lastChat || 0) < 700) return; sess.lastChat = now;
    if (text[0] !== '/') {
      const wide = ch === 1 || ch === 2;
      if (wide && e.level < 3) return this.sysmsg(sess, 'Общий чат открывается с 3 уровня.');
      if (wide && now - (sess.lastWide || 0) < 4000) return this.sysmsg(sess, 'Общий чат: не чаще раза в 4 секунды.');
      if (ch === 3 && now - (sess.lastWhisper || 0) < 1500) return;
      const key = text.toLowerCase();
      if (sess.lastText === key && now - (sess.lastTextAt || 0) < 20000) return this.sysmsg(sess, 'Не повторяйте одно и то же сообщение.');
      sess.lastText = key; sess.lastTextAt = now; if (wide) sess.lastWide = now; if (ch === 3) sess.lastWhisper = now;
    }
    const mu = (require('./store').raw().mutes || {})[e.char.id]; if (mu && mu > now) return this.sysmsg(sess, 'Вам запрещено писать в чат ещё ' + Math.ceil((mu - now) / 60000) + ' мин.');
    if (text[0] === '/') {
      const m = /^\/(\S+)\s*(.*)$/.exec(text), cmd = m ? m[1].toLowerCase() : '', arg = m ? m[2] : '';
      if (cmd === 'inv' || cmd === 'пригласить') return this.partyAction(sess, 0, arg);
      if (cmd === 'г' || cmd === 'p') { const p = e.party; if (!p) return this.sysmsg(sess, 'Вы не в группе.'); const pk = new Writer(S.CHAT).u8(5).i32(e.id).str(e.name).str(arg.slice(0, 160)).u8(sess.bot ? 1 : 0).done(); for (const x of p.members) x.sess.send(pk); return; }
      if (cmd === 'принять') return this.partyAction(sess, 1, '');
      if (cmd === 'выйти' || cmd === 'leave') return this.partyAction(sess, 3, '');
      return this.sysmsg(sess, 'Команды: /пригласить Имя, /принять, /выйти. Сообщение группе: /г текст.');
    }
    const mk = c => new Writer(S.CHAT).u8(c).i32(e.id).str(e.name).str(text).u8(sess.bot ? 1 : 0).done();
    if (ch === 0) { for (const s of this.players.values()) if (dist(s.ent, e) <= CHAT_R) s.send(mk(0)); }
    else if (ch === 1 || ch === 2) { for (const s of this.players.values()) s.send(mk(ch)); }
    else if (ch === 3) {
      const t = this.byName.get(String(to || '').toLowerCase());
      if (!t) { this.sysmsg(sess, 'Игрок «' + to + '» не в сети.'); return; }
      t.send(mk(3)); if (t !== sess) sess.send(mk(4));
    }
  }

  hit(def, base, a, t) {
    if (Math.random() < Math.max(0, 0.05 - (a ? this.md(a, 'acc') : 0)) + (t ? this.md(t, 'evade') : 0)) return { dmg: 0, flag: 1 };
    let d = base * 70 / (def + 20) * (0.9 + Math.random() * 0.2), flag = 0;
    if (Math.random() < 0.08 + (a ? this.md(a, 'crit') : 0)) { d *= 2; flag = 2; }
    return { dmg: Math.max(1, Math.floor(d)), flag };
  }
  /** разница уровней с монстром: слабый герой бьёт монстра много выше уровнем гораздо слабее, а тот бьёт его сильнее */
  levelMod(att, def) {
    if (att.type === 0 && def.type === 1) { const d = def.level - att.level; if (d > 3) return Math.max(0.2, 1 - 0.06 * (d - 3)); }
    else if (att.type === 1 && def.type === 0) { const d = att.level - def.level; if (d > 3) return Math.min(2, 1 + 0.05 * (d - 3)); }
    return 1;
  }
  strike(att, def, o) {
    o = o || {};
    if (def.ret) { const pk0 = new Writer(S.ATTACK).i32(att.id).i32(def.id).i32(0).u8(1).done(); for (const s of new Set([...this.watchers(att), ...this.watchers(def)])) s.send(pk0); return { dmg: 0, flag: 1 }; }   // зверь возвращается домой
    let base = att.atk;
    if (att.type === 0) {
      const buff = Date.now() < att.buffUntil && !o.magic ? att.buffMul : 1;
      base = (o.magic || (!o.mult && att.char.cls === 1) ? att.st.matk * (o.mult ? 1 : 0.7) : att.st.patk) * (o.mult || 1) * buff;
    }
    const gm = def.type === 0 && !o.magic && Date.now() < (def.guardUntil || 0) ? def.guardMul : 1;
    const r = this.hit(def.type === 0 ? (o.magic ? def.st.mdef : def.st.pdef * gm) : def.def, base, att, def);
    r.dmg = Math.max(1, Math.round(r.dmg * this.levelMod(att, def) * (att.type === 0 && def.type === 0 ? PVP_DMG * (1 + this.md(att, 'pvpDmg')) * (1 - this.md(def, 'pvpRed')) : 1) * (def.type === 0 ? 1 - this.md(def, 'dmgRed') : 1)));
    if (att.type === 0 && def.type === 0) this.pvpHit(att, def);
    def.hp = Math.max(0, def.hp - r.dmg);
    const duelWin = def.hp <= 0 && att.type === 0 && def.type === 0 && this.duelOf(def) === att;
    if (duelWin) def.hp = 1;
    const pk = new Writer(S.ATTACK).i32(att.id).i32(def.id).i32(r.dmg).u8(r.flag).done();
    const seen = new Set([...this.watchers(att), ...this.watchers(def)]); for (const s of seen) s.send(pk);
    this.tell(def, this.statusPacket(def));
    const now = Date.now(); if (att.type === 0) att.combatUntil = now + 8000; if (def.type === 0) def.combatUntil = now + 8000;
    if (duelWin) this.duelEnd(att, def);
    else if (def.hp <= 0) this.die(def, att);
  }
  die(e, killer) {
    e.dead = true; e.moving = false; e.target = 0; e.auto = false;
    if (e.type === 0 && e.duel) this.duelCancel(e, e.name + ' погиб, дуэль отменена.');
    if (e.type === 0) this.pvpDeath(e, killer);
    if (e.type === 0) {
      const had = e.char.buffs && Object.keys(e.char.buffs).length > 0;
      if (e.char.bless > Date.now()) { e.char.bless = 0; this.buffPush(e); this.sysmsg(e.sess, had ? 'Благословение спасло ваши баффы и исчезло.' : 'Благословение исчезло.'); }
      else if (had) { e.char.buffs = {}; this.buffRefresh(e); this.sysmsg(e.sess, 'Смерть сняла с вас все баффы.'); }
    }
    this.tell(e, new Writer(S.DIE).i32(e.id).done());
    if (e.type === 1) {
      e.respawnAt = Date.now() + (e.boss ? (e.respawnMs || (20 + Math.random() * 20) * 60000) : RESPAWN_MS);
      if (e.boss && killer && killer.type === 0) this.broadcast('Рейд-босс «' + e.name + '» повержен: ' + killer.name + (killer.party ? ' и его группа' : '') + '!');
      if (killer && killer.type === 0) this.partyKill(killer, e);
      for (const s of this.players.values()) if (s.ent.target === e.id) { s.ent.target = 0; s.ent.auto = false; }
    } else this.sysmsg(e.sess, 'Вы погибли. Нажмите «Вернуться в деревню».');
  }
  giveExp(p, m, share) {
    const diff = p.level - m.level, k = diff > 8 ? 0.1 : diff > 5 ? 0.4 : diff > 3 ? 0.75 : 1;
    const gain = Math.floor(m.exp * k * cfg.rates.xp * (share || 1) * this.clanBonus(p) * (1 + this.md(p, 'exp')) * (p.warZone ? X.WAR.expK : 1));
    this.addExp(p, gain);
    if (p.type === 0) this.clanPoint(p, m.level);
  }
  addExp(p, gain) {
    p.exp += gain; p.sp += Math.floor(gain / 20);
    let up = false;
    while (p.level < D.MAX_LEVEL && p.exp >= D.expFor(p.level + 1)) { p.level++; up = true; }
    if (up) {
      this.recalc(p); p.hp = p.maxHp; p.mp = p.maxMp;
      this.sysmsg(p.sess, 'Вы достигли уровня ' + p.level + '!');
      p.sess.send(this.userInfo(p)); this.tell(p, this.statusPacket(p)); this.persist(p); this.sendSkills(p.sess);
    }
    p.sess.send(new Writer(S.EXP).i32(p.level).i64(p.exp).i64(D.expFor(p.level)).i64(D.expFor(p.level + 1)).i32(p.sp).i32(gain).done());
  }

  step(dt) {
    const now = Date.now(); this.t += dt; this.buildGrid();
    for (const e of this.ents.values()) {
      if (e.dead) { if (e.type === 1 && now >= e.respawnAt) this.respawn(e); continue; }
      if (e.moving) {
        const d = Math.hypot(e.dx - e.x, e.dy - e.y), s = e.speed * dt, ox = e.x, oy = e.y, was = X.inDungeon(e);
        if (d <= s) { e.x = e.dx; e.y = e.dy; e.moving = false; if (e.type === 0) this.tell(e, this.stopPacket(e)); }
        else { e.x += (e.dx - e.x) / d * s; e.y += (e.dy - e.y) / d * s; }
        if (X.inDungeon(e) !== was) { e.x = ox; e.y = oy; e.dx = ox; e.dy = oy; e.moving = false; if (e.type === 0) this.tell(e, this.stopPacket(e)); }   // стены подземелья
      }
      if (e.type === 0) this.stepPlayer(e, now); else if (e.type === 1) this.stepMob(e, now);
    }
    if (Math.floor(this.t * 2) !== Math.floor((this.t - dt) * 2)) for (const s of this.players.values()) this.refreshView(s);
    if (Math.floor(this.t) !== Math.floor(this.t - dt)) { this.regen(now); this.siegeTick(now); this.buffTick(now); this.pvpTick(now); }
    if (now - this.lastSave > SAVE_MS) { this.lastSave = now; for (const s of this.players.values()) this.persist(s.ent); }
  }
  stepPlayer(e, now) {
    if (e.queued) this.stepQueued(e, now);
    if (!e.auto) return;
    const t = this.ents.get(e.target);
    if (!t || t.dead) { e.auto = false; return; }
    if (t.type === 0 && !this.pvpOk(e, t)) { e.auto = false; return; }
    const d = dist(e, t), rng = e.st.range + 10;
    if (d > rng) { if (!e.moving || Math.hypot(e.dx - t.x, e.dy - t.y) > 30) this.startMove(e, t.x - (t.x - e.x) / d * (rng - 15), t.y - (t.y - e.y) / d * (rng - 15)); return; }
    if (e.moving) { e.moving = false; this.tell(e, this.stopPacket(e)); }
    if (now >= e.atkAt) { e.atkAt = now + 500000 / e.st.atkSpd; this.strike(e, t); if (!t.dead) t.target = e.id; }
  }
  stepMob(e, now) {
    // возвращение домой: зверя нельзя снова зацепить, пока он не дойдёт (иначе он дёргался на границе и здоровье сбрасывалось каждый тик)
    if (e.ret) {
      e.target = 0;
      if (!e.moving || now > e.retUntil) { e.ret = false; if (e.moving) { e.x = e.homeX; e.y = e.homeY; e.dx = e.x; e.dy = e.y; e.moving = false; this.tell(e, this.stopPacket(e)); } }
      return;
    }
    let t = e.target ? this.ents.get(e.target) : null;
    if (t && (t.dead || t.type !== 0)) { t = null; e.target = 0; }
    if (!t && e.aggro) {
      for (const p of this.near(e.x, e.y, true)) {
        if (p.dead || dist(p, e) > e.aggro || D.inSafe(p) || p.level - e.level > 8) continue;
        e.target = p.id; t = p; break;
      }
    }
    if (t) {
      if (Math.hypot(e.x - e.homeX, e.y - e.homeY) > LEASH || D.inSafe(t)) { e.target = 0; e.hp = e.maxHp; e.ret = true; e.retUntil = now + 30000; this.tell(e, this.statusPacket(e)); this.startMove(e, e.homeX, e.homeY); return; }
      const d = dist(e, t);
      if (d > 40) { if (!e.moving || Math.hypot(e.dx - t.x, e.dy - t.y) > 40) this.startMove(e, t.x - (t.x - e.x) / d * 30, t.y - (t.y - e.y) / d * 30); }
      else {
        if (e.moving) { e.moving = false; this.tell(e, this.stopPacket(e)); }
        if (now >= e.atkAt) { e.atkAt = now + 2000; this.strike(e, t); }
      }
    } else if (!e.moving && Math.random() < 0.01) {
      const a = Math.random() * Math.PI * 2, r = Math.random() * 120;
      this.startMove(e, e.homeX + Math.cos(a) * r, e.homeY + Math.sin(a) * r);
    }
  }
  respawn(e) {
    if (e.boss) this.broadcast('Рейд-босс «' + e.name + '» (ур. ' + e.level + ') появился в мире!');
    e.dead = false; e.hp = e.maxHp; e.x = e.homeX; e.y = e.homeY; e.dx = e.x; e.dy = e.y; e.moving = false; e.target = 0; e.ret = false;
    for (const s of this.players.values()) if (dist(s.ent, e) <= VIEW) { s.known.add(e.id); s.send(this.spawnPacket(e)); }
  }
  regen(now) {
    this.regenN = (this.regenN || 0) + 1;
    for (const s of this.players.values()) {
      const e = s.ent; if (e.dead) continue;
      // вне боя здоровье и мана восстанавливаются быстрее, в бою втрое медленнее
      const k = (now < e.combatUntil ? 0.0035 : 0.012) * (1 + this.md(e, 'hpRegen')), km = (now < e.combatUntil ? 0.0035 : 0.012) * (1 + this.md(e, 'mpRegen'));
      if (e.hp < e.maxHp || e.mp < e.maxMp) { e.hp = Math.min(e.maxHp, e.hp + Math.ceil(e.maxHp * k)); e.mp = Math.min(e.maxMp, e.mp + Math.ceil(e.maxMp * km * 1.3)); const pk = this.statusPacket(e); s.send(pk); if (this.regenN % 4 === 0 && e.seenBy) for (const o of e.seenBy) o.send(pk); }
    }
  }
  online() { return this.players.size - (this.botCount | 0); }   // только живые люди
  bots() { return this.botCount | 0; }
}
require('./play')(World); require('./party')(World); require('./trade')(World); require('./clan')(World); require('./siege')(World); require('./daily')(World); require('./rank')(World); require('./pvp')(World); require('./honor')(World); require('./buffs')(World);
module.exports = { World };
